using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Npgsql;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;
using RepositorioTutorias.Services;

namespace RepositorioTutorias.Controllers;

// Pantallas "Mis carpetas" (tutor) y "Carpetas por periodo" (administrador) del prototipo.
public class CarpetasController : Controller
{
    private readonly Db _db;
    private readonly IWebHostEnvironment _env;

    public CarpetasController(Db db, IWebHostEnvironment env)
    {
        _db = db;
        _env = env;
    }

    public async Task<IActionResult> Index(int? periodo, int? asignacion)
    {
        if (User.EsAdmin()) return await CarpetasPorPeriodo(periodo);
        if (User.EsCoordinador()) return RedirectToAction("Index", "Seguimiento");
        return await MisCarpetas(periodo, asignacion);
    }

    // ---------- TUTOR: Mis carpetas ----------
    private async Task<IActionResult> MisCarpetas(int? periodo, int? asignacion)
    {
        var v = new MisCarpetasVista();
        var yo = new NpgsqlParameter("u", User.Id());

        v.Periodos = await _db.ConsultarAsync(@"
            SELECT DISTINCT p.id_periodo, p.nombre, p.estado, p.fecha_inicio
            FROM asignacion_tutoria a JOIN periodo p ON p.id_periodo = a.id_periodo
            WHERE a.id_usuario = @u
            ORDER BY p.fecha_inicio DESC", ConsultasTutorias.MapearPeriodo, yo);
        v.IdPeriodo = ConsultasTutorias.Elegir(v.Periodos, periodo);

        if (v.IdPeriodo != null)
        {
            v.Asignaciones = await _db.ConsultarAsync(
                ConsultasTutorias.SelectAsignacion +
                " WHERE a.id_usuario = @u AND a.id_periodo = @p ORDER BY c.nombre, a.semestre, a.paralelo",
                ConsultasTutorias.MapearAsignacion,
                new NpgsqlParameter("u", User.Id()), new NpgsqlParameter("p", v.IdPeriodo));
            v.Asignacion = v.Asignaciones.FirstOrDefault(a => a.Id == asignacion) ?? v.Asignaciones.FirstOrDefault();
            if (v.Asignacion != null) v.Carpetas = await ConsultasTutorias.CarpetasDe(_db, v.Asignacion);
        }

        v.Formatos = (int)(await _db.ConsultarAsync("SELECT COUNT(*) FROM formato WHERE activo", r => r.GetInt64(0)))[0];
        return View("MisCarpetas", v);
    }

    // ---------- ADMIN: Carpetas por periodo ----------
    private async Task<IActionResult> CarpetasPorPeriodo(int? periodo)
    {
        var v = new CarpetasPeriodoVista { Periodos = await ConsultasTutorias.Periodos(_db) };
        v.IdPeriodo = ConsultasTutorias.Elegir(v.Periodos, periodo);
        if (v.IdPeriodo != null)
            v.Carpetas = await _db.ConsultarAsync(@"
                SELECT pc.id, pc.id_categoria, c.nombre, pc.activa, NULL::int,
                       e.cursos_asignados, e.cursos_entregados
                FROM periodo_categoria pc
                JOIN categoria_documental c ON c.id_categoria = pc.id_categoria
                JOIN vw_entregas_carpeta e ON e.id_carpeta = pc.id
                WHERE pc.id_periodo = @p ORDER BY pc.id",
                r =>
                {
                    var c = ConsultasTutorias.MapearCarpeta(r);
                    c.Asignados = (int)r.GetInt64(5);
                    c.Entregados = (int)r.GetInt64(6);
                    return c;
                },
                new NpgsqlParameter("p", v.IdPeriodo));
        return View("PorPeriodo", v);
    }

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Admin)]
    public async Task<IActionResult> Alternar(int id, int periodo)
    {
        await _db.EjecutarAsync("UPDATE periodo_categoria SET activa = NOT activa WHERE id = @id",
            new NpgsqlParameter("id", id));
        return RedirectToAction(nameof(Index), new { periodo });
    }

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Admin)]
    public async Task<IActionResult> Nueva(int periodo, string? nombre)
    {
        nombre = (nombre ?? "").Trim();
        if (nombre.Length == 0 || nombre.Length > 100)
        {
            TempData["Error"] = "Escribe el nombre de la carpeta (máximo 100 caracteres).";
            return RedirectToAction(nameof(Index), new { periodo });
        }

        // Reutiliza la categoría si ya existe con ese nombre
        var ids = await _db.ConsultarAsync(
            "SELECT id_categoria FROM categoria_documental WHERE lower(nombre) = lower(@n)",
            r => r.GetInt32(0), new NpgsqlParameter("n", nombre));
        var idCategoria = ids.Count > 0
            ? ids[0]
            : (await _db.ConsultarAsync(
                "INSERT INTO categoria_documental (nombre) VALUES (@n) RETURNING id_categoria",
                r => r.GetInt32(0), new NpgsqlParameter("n", nombre)))[0];

        await _db.EjecutarAsync(@"
            INSERT INTO periodo_categoria (id_periodo, id_categoria) VALUES (@p, @c)
            ON CONFLICT (id_periodo, id_categoria) DO UPDATE SET activa = true",
            new NpgsqlParameter("p", periodo), new NpgsqlParameter("c", idCategoria));
        TempData["Ok"] = $"Carpeta \"{nombre}\" agregada al periodo.";
        return RedirectToAction(nameof(Index), new { periodo });
    }

    // ---------- ADMIN: quién subió en esta carpeta ----------
    [Authorize(Roles = Sesion.Admin)]
    public async Task<IActionResult> Entregas(int id)
    {
        var carpetas = await _db.ConsultarAsync(@"
            SELECT pc.id, pc.id_categoria, c.nombre, pc.activa, NULL::int, pc.id_periodo, p.nombre
            FROM periodo_categoria pc
            JOIN categoria_documental c ON c.id_categoria = pc.id_categoria
            JOIN periodo p ON p.id_periodo = pc.id_periodo
            WHERE pc.id = @id",
            r => (Carpeta: ConsultasTutorias.MapearCarpeta(r), IdPeriodo: r.GetInt32(5), Periodo: r.GetString(6)),
            new NpgsqlParameter("id", id));
        if (carpetas.Count == 0) return NotFound();

        var v = new EntregasCarpetaVista
        {
            Carpeta = carpetas[0].Carpeta, IdPeriodo = carpetas[0].IdPeriodo, Periodo = carpetas[0].Periodo
        };
        v.Cursos = await _db.ConsultarAsync(
            ConsultasTutorias.SelectAsignacion.Replace("SELECT a.id,", "SELECT d.id_documento, d.fecha_subida, a.id,") + @"
            LEFT JOIN LATERAL (
                SELECT id_documento, fecha_subida FROM documento
                WHERE asignacion_id = a.id AND periodo_categoria_id = @c AND NOT anulado
                ORDER BY fecha_subida DESC LIMIT 1) d ON true
            WHERE a.id_periodo = @p
            ORDER BY d.id_documento IS NOT NULL, c.nombre, a.semestre, a.paralelo, u.nombres",
            r => new EntregaCurso
            {
                IdDocumento = r.IsDBNull(0) ? null : r.GetInt32(0),
                Fecha = r.IsDBNull(1) ? null : r.GetDateTime(1),
                Asignacion = new AsignacionTutoria
                {
                    Id = r.GetInt32(2), IdUsuario = r.GetInt32(3), Tutor = r.GetString(4),
                    IdPeriodo = r.GetInt32(5), Periodo = r.GetString(6),
                    IdCarrera = r.GetInt32(7), Carrera = r.GetString(8),
                    Semestre = r.GetInt16(9), Paralelo = r.GetString(10)
                }
            },
            new NpgsqlParameter("c", id), new NpgsqlParameter("p", v.IdPeriodo));
        return View(v);
    }

    // ---------- TUTOR: Subir documento ----------
    private async Task<SubirDocumentoVista?> CargarSubida(int asignacion, int carpeta)
    {
        var a = await ConsultasTutorias.Asignacion(_db, asignacion);
        if (a == null || a.IdUsuario != User.Id()) return null;
        var c = (await ConsultasTutorias.CarpetasDe(_db, a)).FirstOrDefault(x => x.Id == carpeta);
        return c == null ? null : new SubirDocumentoVista { Asignacion = a, Carpeta = c };
    }

    [Authorize(Roles = Sesion.Tutor)]
    public async Task<IActionResult> Subir(int asignacion, int carpeta)
    {
        var v = await CargarSubida(asignacion, carpeta);
        return v == null ? NotFound() : View(v);
    }

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Tutor)]
    [RequestSizeLimit(Archivos.TamanoMaximo + 1024 * 1024)]
    public async Task<IActionResult> Subir(int asignacion, int carpeta, IFormFile? archivo)
    {
        var v = await CargarSubida(asignacion, carpeta);
        if (v == null) return NotFound();

        var (tipo, error) = Archivos.Validar(archivo, "PDF", "DOCX");
        if (error != null) { v.Error = error; return View(v); }

        var bytes = await Archivos.Leer(archivo!);
        try
        {
            // Si ya había un documento en la carpeta, el nuevo lo reemplaza
            if (v.Carpeta.IdDocumento != null)
                await _db.EjecutarAsync("CALL sp_anular_documento(@id, @motivo)",
                    new NpgsqlParameter("id", v.Carpeta.IdDocumento.Value),
                    new NpgsqlParameter("motivo", "Reemplazado por el tutor"));

            // El documento y su contenido se guardan juntos en una sola sentencia
            var a = v.Asignacion;
            var id = (await _db.ConsultarAsync(@"
                WITH nuevo AS (
                    INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo, tamano_bytes,
                                           id_usuario, id_periodo, id_categoria, id_carrera,
                                           asignacion_id, periodo_categoria_id)
                    VALUES (@titulo, @nombre, @ruta, @tipo, @tamano, @u, @p, @cat, @car, @a, @pc)
                    RETURNING id_documento)
                INSERT INTO documento_contenido (id_documento, contenido)
                SELECT id_documento, @contenido FROM nuevo
                RETURNING id_documento",
                r => r.GetInt32(0),
                new NpgsqlParameter("titulo", $"{v.Carpeta.Nombre} · {a.Corto}"),
                new NpgsqlParameter("nombre", Path.GetFileName(archivo!.FileName)),
                new NpgsqlParameter("ruta", Archivos.EnLaBase),
                new NpgsqlParameter("tipo", tipo),
                new NpgsqlParameter("tamano", bytes.Length),
                new NpgsqlParameter("u", a.IdUsuario),
                new NpgsqlParameter("p", a.IdPeriodo),
                new NpgsqlParameter("cat", v.Carpeta.IdCategoria),
                new NpgsqlParameter("car", a.IdCarrera),
                new NpgsqlParameter("a", a.Id),
                new NpgsqlParameter("pc", v.Carpeta.Id),
                new NpgsqlParameter("contenido", NpgsqlTypes.NpgsqlDbType.Bytea) { Value = bytes }))[0];
            return RedirectToAction(nameof(Entregado), new { id });
        }
        catch (PostgresException ex)
        {
            v.Error = ex.MessageText;   // p. ej. "No se pueden subir documentos a un periodo cerrado"
            return View(v);
        }
    }

    // ---------- TUTOR: Documento entregado ----------
    [Authorize(Roles = Sesion.Tutor)]
    public async Task<IActionResult> Entregado(int id)
    {
        var datos = await _db.ConsultarAsync(
            "SELECT asignacion_id, periodo_categoria_id FROM documento WHERE id_documento = @id AND id_usuario = @u AND NOT anulado",
            r => (A: r.IsDBNull(0) ? 0 : r.GetInt32(0), C: r.IsDBNull(1) ? 0 : r.GetInt32(1)),
            new NpgsqlParameter("id", id), new NpgsqlParameter("u", User.Id()));
        if (datos.Count == 0) return NotFound();
        var v = await CargarSubida(datos[0].A, datos[0].C);
        return v == null ? NotFound() : View(v);
    }

    // ---------- Ver documento (tutor dueño, administrador o coordinador) ----------
    public async Task<IActionResult> Ver(int id)
    {
        var docs = await _db.ConsultarAsync(
            @"SELECT d.nombre_archivo, d.tipo_archivo, d.id_usuario, d.ruta_archivo
              FROM documento d WHERE d.id_documento = @id AND NOT d.anulado",
            r => (Nombre: r.GetString(0), Tipo: r.GetString(1), Usuario: r.GetInt32(2), Ruta: r.GetString(3)),
            new NpgsqlParameter("id", id));
        if (docs.Count == 0) return NotFound();
        var d = docs[0];
        if (User.EsTutor() && d.Usuario != User.Id()) return Forbid();

        var bytes = await ArchivosBd.Documento(_db, _env, id, d.Ruta);
        if (bytes == null)
        {
            TempData["Error"] = "El archivo ya no está en el servidor. Vuelve a subirlo.";
            return RedirectToAction(nameof(Index));
        }
        // El PDF se abre en el navegador; el Word se descarga
        return d.Tipo == "PDF"
            ? File(bytes, Archivos.TipoContenido(d.Tipo))
            : File(bytes, Archivos.TipoContenido(d.Tipo), d.Nombre);
    }
}
