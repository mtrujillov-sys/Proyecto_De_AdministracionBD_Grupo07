using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Npgsql;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;
using RepositorioTutorias.Services;

namespace RepositorioTutorias.Controllers;

// Formatos (Word, PDF, PowerPoint, Excel o enlaces): el tutor los descarga; el administrador los sube, reemplaza o quita.
public class FormatosController : Controller
{
    private static readonly string[] Grupos = { "WORD", "PDF", "POWERPOINT", "EXCEL", Archivos.Enlace };
    private readonly Db _db;
    private readonly IWebHostEnvironment _env;

    public FormatosController(Db db, IWebHostEnvironment env)
    {
        _db = db;
        _env = env;
    }

    public async Task<IActionResult> Index()
    {
        var lista = await _db.ConsultarAsync(
            "SELECT id, nombre, nombre_archivo, tipo_archivo, url_enlace FROM formato WHERE activo ORDER BY id",
            r => new Formato { Id = r.GetInt32(0), Nombre = r.GetString(1), NombreArchivo = r.GetString(2), TipoArchivo = r.GetString(3),
                               Url = r.IsDBNull(4) ? null : r.GetString(4) });
        return View(lista);
    }

    public async Task<IActionResult> Descargar(int id)
    {
        var f = await _db.ConsultarAsync(
            "SELECT ruta_archivo, nombre_archivo, tipo_archivo, url_enlace FROM formato WHERE id = @id AND activo",
            r => (Ruta: r.GetString(0), Nombre: r.GetString(1), Tipo: r.GetString(2), Url: r.IsDBNull(3) ? null : r.GetString(3)),
            new NpgsqlParameter("id", id));
        if (f.Count == 0) return NotFound();
        if (f[0].Tipo == Archivos.Enlace && f[0].Url != null) return Redirect(f[0].Url!);
        var bytes = await ArchivosBd.Formato(_db, _env, id, f[0].Ruta);
        if (bytes == null)
        {
            TempData["Error"] = "El archivo del formato ya no está. Pide al administrador que lo reemplace.";
            return RedirectToAction(nameof(Index));
        }
        return File(bytes, Archivos.TipoContenido(f[0].Tipo), f[0].Nombre);
    }

    private static TipoSubidaVista Selector(string? elegido = null, string? enlace = null) =>
        new() { Grupos = Grupos, Elegido = (elegido ?? "WORD").ToUpperInvariant(), Enlace = enlace };

    [Authorize(Roles = Sesion.Admin)]
    public IActionResult Crear()
    {
        ViewBag.Tipo = Selector();
        return View();
    }

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Admin)]
    [RequestSizeLimit(Archivos.TamanoMaximo + 1024 * 1024)]
    public async Task<IActionResult> Crear(string? nombre, string? tipo, IFormFile? archivo, string? enlace)
    {
        nombre = (nombre ?? "").Trim();
        var (subida, error) = Archivos.ValidarSubida(tipo, archivo, enlace, Grupos);
        if (nombre.Length == 0) error = "Escribe el nombre del formato";
        if (error != null)
        {
            ViewBag.Error = error;
            ViewBag.Nombre = nombre;
            ViewBag.Tipo = Selector(tipo, enlace);
            return View();
        }
        await Guardar(null, nombre.Length > 150 ? nombre[..150] : nombre, subida!);
        TempData["Ok"] = $"Formato \"{nombre}\" subido.";
        return RedirectToAction(nameof(Index));
    }

    [Authorize(Roles = Sesion.Admin)]
    public async Task<IActionResult> Reemplazar(int id)
    {
        var f = await _db.ConsultarAsync("SELECT nombre, tipo_archivo, url_enlace FROM formato WHERE id = @id AND activo",
            r => (Nombre: r.GetString(0), Tipo: r.GetString(1), Url: r.IsDBNull(2) ? null : r.GetString(2)),
            new NpgsqlParameter("id", id));
        if (f.Count == 0) return NotFound();
        ViewBag.Id = id;
        ViewBag.Nombre = f[0].Nombre;
        ViewBag.Tipo = Selector(GrupoDe(f[0].Tipo), f[0].Url);
        return View("Crear");
    }

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Admin)]
    [RequestSizeLimit(Archivos.TamanoMaximo + 1024 * 1024)]
    public async Task<IActionResult> Reemplazar(int id, string? nombre, string? tipo, IFormFile? archivo, string? enlace)
    {
        nombre = (nombre ?? "").Trim();
        var (subida, error) = Archivos.ValidarSubida(tipo, archivo, enlace, Grupos);
        if (nombre.Length == 0) error = "Escribe el nombre del formato";
        if (error != null)
        {
            ViewBag.Id = id;
            ViewBag.Error = error;
            ViewBag.Nombre = nombre;
            ViewBag.Tipo = Selector(tipo, enlace);
            return View("Crear");
        }
        if (await Guardar(id, nombre.Length > 150 ? nombre[..150] : nombre, subida!) == 0) return NotFound();
        TempData["Ok"] = "Formato reemplazado.";
        return RedirectToAction(nameof(Index));
    }

    // Inserta (id = null) o reemplaza un formato con un archivo o un enlace
    private async Task<int> Guardar(int? id, string nombre, Archivos.Subida subida)
    {
        var bytes = subida.Archivo == null ? null : await Archivos.Leer(subida.Archivo);
        var sql = id == null
            ? @"INSERT INTO formato (nombre, nombre_archivo, ruta_archivo, tipo_archivo, tamano_bytes, contenido, url_enlace)
                VALUES (@n, @a, @r, @t, @s, @c, @u)"
            : @"UPDATE formato SET nombre = @n, nombre_archivo = @a, ruta_archivo = @r, tipo_archivo = @t,
                       tamano_bytes = @s, contenido = @c, url_enlace = @u, fecha_subida = now()
                WHERE id = @id AND activo";
        return await _db.EjecutarAsync(sql,
            new NpgsqlParameter("n", nombre),
            new NpgsqlParameter("a", subida.NombreArchivo),
            new NpgsqlParameter("r", subida.Url != null ? Archivos.EsEnlace : Archivos.EnLaBase),
            new NpgsqlParameter("t", subida.Tipo),
            new NpgsqlParameter("s", bytes?.Length ?? 0),
            new NpgsqlParameter("c", NpgsqlTypes.NpgsqlDbType.Bytea) { Value = (object?)bytes ?? DBNull.Value },
            new NpgsqlParameter("u", NpgsqlTypes.NpgsqlDbType.Varchar) { Value = (object?)subida.Url ?? DBNull.Value },
            new NpgsqlParameter("id", id ?? 0));
    }

    private static string GrupoDe(string tipo) =>
        Archivos.Grupos.FirstOrDefault(g => g.Value.Contains(tipo)).Key ?? (tipo == Archivos.Enlace ? Archivos.Enlace : "WORD");

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Admin)]
    public async Task<IActionResult> Quitar(int id)
    {
        await _db.EjecutarAsync("UPDATE formato SET activo = false WHERE id = @id", new NpgsqlParameter("id", id));
        TempData["Ok"] = "Formato quitado. Los tutores ya no lo verán.";
        return RedirectToAction(nameof(Index));
    }
}
