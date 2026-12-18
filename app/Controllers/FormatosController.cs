using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Npgsql;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;
using RepositorioTutorias.Services;

namespace RepositorioTutorias.Controllers;

// Formatos en Word: el tutor los descarga; el administrador los sube, reemplaza o quita.
public class FormatosController : Controller
{
    private static readonly string[] Permitidos = { "DOCX", "DOC", "PDF", "XLSX" };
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
            "SELECT id, nombre, nombre_archivo, tipo_archivo FROM formato WHERE activo ORDER BY id",
            r => new Formato { Id = r.GetInt32(0), Nombre = r.GetString(1), NombreArchivo = r.GetString(2), TipoArchivo = r.GetString(3) });
        return View(lista);
    }

    public async Task<IActionResult> Descargar(int id)
    {
        var f = await _db.ConsultarAsync(
            "SELECT ruta_archivo, nombre_archivo, tipo_archivo FROM formato WHERE id = @id AND activo",
            r => (Ruta: r.GetString(0), Nombre: r.GetString(1), Tipo: r.GetString(2)),
            new NpgsqlParameter("id", id));
        if (f.Count == 0) return NotFound();
        var archivo = Path.Combine(_env.WebRootPath, f[0].Ruta);
        if (!System.IO.File.Exists(archivo))
        {
            TempData["Error"] = "El archivo del formato ya no está en el servidor. Pide al administrador que lo vuelva a subir.";
            return RedirectToAction(nameof(Index));
        }
        return PhysicalFile(archivo, Archivos.TipoContenido(f[0].Tipo), f[0].Nombre);
    }

    [Authorize(Roles = Sesion.Admin)]
    public IActionResult Crear() => View();

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Admin)]
    [RequestSizeLimit(Archivos.TamanoMaximo + 1024 * 1024)]
    public async Task<IActionResult> Crear(string? nombre, IFormFile? archivo)
    {
        nombre = (nombre ?? "").Trim();
        var (tipo, error) = Archivos.Validar(archivo, Permitidos);
        if (nombre.Length == 0) error = "Escribe el nombre del formato";
        if (error != null)
        {
            ViewBag.Error = error;
            ViewBag.Nombre = nombre;
            return View();
        }
        var ruta = await Archivos.Guardar(_env, archivo!, "formatos");
        await _db.EjecutarAsync(@"
            INSERT INTO formato (nombre, nombre_archivo, ruta_archivo, tipo_archivo, tamano_bytes)
            VALUES (@n, @a, @r, @t, @s)",
            new NpgsqlParameter("n", nombre.Length > 150 ? nombre[..150] : nombre),
            new NpgsqlParameter("a", Path.GetFileName(archivo!.FileName)),
            new NpgsqlParameter("r", ruta),
            new NpgsqlParameter("t", tipo),
            new NpgsqlParameter("s", (int)archivo.Length));
        TempData["Ok"] = $"Formato \"{nombre}\" subido.";
        return RedirectToAction(nameof(Index));
    }

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Admin)]
    [RequestSizeLimit(Archivos.TamanoMaximo + 1024 * 1024)]
    public async Task<IActionResult> Reemplazar(int id, IFormFile? archivo)
    {
        var (tipo, error) = Archivos.Validar(archivo, Permitidos);
        if (error != null)
        {
            TempData["Error"] = error;
            return RedirectToAction(nameof(Index));
        }
        var anterior = await _db.ConsultarAsync("SELECT ruta_archivo FROM formato WHERE id = @id",
            r => r.GetString(0), new NpgsqlParameter("id", id));
        if (anterior.Count == 0) return NotFound();

        var ruta = await Archivos.Guardar(_env, archivo!, "formatos");
        await _db.EjecutarAsync(@"
            UPDATE formato SET nombre_archivo = @a, ruta_archivo = @r, tipo_archivo = @t,
                               tamano_bytes = @s, fecha_subida = now()
            WHERE id = @id",
            new NpgsqlParameter("a", Path.GetFileName(archivo!.FileName)),
            new NpgsqlParameter("r", ruta),
            new NpgsqlParameter("t", tipo),
            new NpgsqlParameter("s", (int)archivo.Length),
            new NpgsqlParameter("id", id));
        Archivos.Borrar(_env, anterior[0]);
        TempData["Ok"] = "Formato reemplazado.";
        return RedirectToAction(nameof(Index));
    }

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Admin)]
    public async Task<IActionResult> Quitar(int id)
    {
        await _db.EjecutarAsync("UPDATE formato SET activo = false WHERE id = @id", new NpgsqlParameter("id", id));
        TempData["Ok"] = "Formato quitado. Los tutores ya no lo verán.";
        return RedirectToAction(nameof(Index));
    }
}
