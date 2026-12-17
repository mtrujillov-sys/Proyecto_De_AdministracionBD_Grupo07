using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Npgsql;
using NpgsqlTypes;
using RepositorioTutorias.Data;
using RepositorioTutorias.Services;

namespace RepositorioTutorias.Controllers;

public record Tutoria(int? Id, int IdCarrera, int IdPeriodo, string Nombre)
{
    public string Clave => Id?.ToString() ?? $"prueba-{IdCarrera}";
}

public record Carpeta(int IdCategoria, string Nombre, int? IdPeriodoCategoria,
                      int? IdDocumento, string? Archivo, DateTime? Fecha);

public class TutorController : Controller
{
    private const int TamanoMaximo = 10 * 1024 * 1024; // 10 MB

    private readonly Db _db;
    private readonly AlmacenArchivos _almacen;

    public TutorController(Db db, AlmacenArchivos almacen)
    {
        _db = db;
        _almacen = almacen;
    }

    private int IdUsuario => int.Parse(User.FindFirst(ClaimTypes.NameIdentifier)!.Value);

    private static NpgsqlParameter Entero(string nombre, int? valor) =>
        new(nombre, NpgsqlDbType.Integer) { Value = (object?)valor ?? DBNull.Value };

    private async Task<List<Tutoria>> Tutorias()
    {
        try
        {
            return await _db.ConsultarAsync(
                @"SELECT a.id, a.carrera_id, a.periodo_id,
                         c.nombre || ' - semestre ' || a.semestre::text || ' - paralelo ' || a.paralelo::text
                  FROM asignacion_tutoria a
                  JOIN carrera c ON c.id_carrera = a.carrera_id
                  WHERE a.usuario_id = @u
                  ORDER BY 4",
                r => new Tutoria(r.GetInt32(0), r.GetInt32(1), r.GetInt32(2), r.GetString(3)),
                Entero("u", IdUsuario));
        }
        catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.UndefinedTable)
        {
            // Datos de prueba mientras no exista la tabla de asignaciones
            return await _db.ConsultarAsync(
                @"SELECT c.id_carrera, p.id_periodo, c.nombre || ' - tutoria de prueba'
                  FROM carrera c
                  CROSS JOIN (SELECT id_periodo FROM periodo WHERE estado <> 'CERRADO'
                              ORDER BY id_periodo DESC LIMIT 1) p
                  ORDER BY c.nombre",
                r => new Tutoria(null, r.GetInt32(0), r.GetInt32(1), r.GetString(2)));
        }
    }

    // to_jsonb permite funcionar antes y despues de que existan las columnas id y activa
    private Task<List<Carpeta>> Carpetas(Tutoria t) => _db.ConsultarAsync(
        @"SELECT c.id_categoria, c.nombre, (to_jsonb(pc)->>'id')::int,
                 d.id_documento, d.nombre_archivo, d.fecha_subida
          FROM periodo_categoria pc
          JOIN categoria_documental c ON c.id_categoria = pc.id_categoria
          LEFT JOIN LATERAL (
              SELECT id_documento, nombre_archivo, fecha_subida FROM documento
              WHERE NOT anulado AND id_usuario = @u AND id_carrera = @ca
                AND id_periodo = pc.id_periodo AND id_categoria = pc.id_categoria
                AND asignacion_id IS NOT DISTINCT FROM @a
              ORDER BY fecha_subida DESC LIMIT 1) d ON true
          WHERE pc.id_periodo = @p AND COALESCE((to_jsonb(pc)->>'activa')::boolean, true)
          ORDER BY c.id_categoria",
        r => new Carpeta(r.GetInt32(0), r.GetString(1),
            r.IsDBNull(2) ? null : r.GetInt32(2),
            r.IsDBNull(3) ? null : r.GetInt32(3),
            r.IsDBNull(4) ? null : r.GetString(4),
            r.IsDBNull(5) ? null : r.GetDateTime(5)),
        Entero("u", IdUsuario), Entero("ca", t.IdCarrera), Entero("p", t.IdPeriodo), Entero("a", t.Id));

    public async Task<IActionResult> Index(string? tutoria)
    {
        var tutorias = await Tutorias();
        var actual = tutorias.FirstOrDefault(t => t.Clave == tutoria) ?? tutorias.FirstOrDefault();
        ViewBag.Tutorias = tutorias;
        ViewBag.Actual = actual;
        return View(actual == null ? new List<Carpeta>() : await Carpetas(actual));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Subir(string tutoria, int categoria, IFormFile? archivo)
    {
        // Se vuelve a comprobar en el servidor que la tutoria y la carpeta sean validas
        var t = (await Tutorias()).FirstOrDefault(x => x.Clave == tutoria);
        if (t == null) return Forbid();
        var carpeta = (await Carpetas(t)).FirstOrDefault(x => x.IdCategoria == categoria);
        if (carpeta == null) return NotFound();

        var volver = RedirectToAction(nameof(Index), new { tutoria });
        var ext = Path.GetExtension(archivo?.FileName ?? "").ToLowerInvariant();
        if (archivo == null || archivo.Length == 0 || archivo.Length > TamanoMaximo
            || (ext != ".pdf" && ext != ".docx"))
        {
            TempData["Error"] = "Elija un archivo PDF o Word (.docx) de hasta 10 MB";
            return volver;
        }

        var cerrado = await _db.ConsultarAsync(
            "SELECT 1 FROM periodo WHERE id_periodo = @p AND estado = 'CERRADO'",
            r => r.GetInt32(0), Entero("p", t.IdPeriodo));
        if (cerrado.Count > 0)
        {
            TempData["Error"] = "El periodo está cerrado y no recibe documentos";
            return volver;
        }

        string ruta;
        try
        {
            ruta = await _almacen.GuardarAsync(archivo);
        }
        catch (HttpRequestException)
        {
            TempData["Error"] = "No se pudo guardar el archivo. Intente de nuevo";
            return volver;
        }

        try
        {
            var titulo = $"{carpeta.Nombre} - {t.Nombre}";
            await _db.EjecutarAsync(
                @"INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, ruta_storage, tipo_archivo,
                      tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera,
                      asignacion_id, periodo_categoria_id)
                  VALUES (@titulo, @nombre, @ruta, @ruta, @tipo, @tamano, @u, @p, @cat, @ca, @a, @pc)",
                new NpgsqlParameter("titulo", titulo.Length > 200 ? titulo[..200] : titulo),
                new NpgsqlParameter("nombre", Path.GetFileName(archivo.FileName)),
                new NpgsqlParameter("ruta", ruta),
                new NpgsqlParameter("tipo", ext == ".pdf" ? "PDF" : "DOCX"),
                new NpgsqlParameter("tamano", (int)archivo.Length),
                Entero("u", IdUsuario), Entero("p", t.IdPeriodo), Entero("cat", categoria),
                Entero("ca", t.IdCarrera), Entero("a", t.Id), Entero("pc", carpeta.IdPeriodoCategoria));
            TempData["Ok"] = "Documento subido";
        }
        catch (PostgresException ex)
        {
            TempData["Error"] = "No se pudo registrar el documento: " + ex.MessageText;
        }
        return volver;
    }
}
