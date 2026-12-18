using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Npgsql;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;

namespace RepositorioTutorias.Controllers;

// Asignaciones: cada tutor puede tener varios cursos (carrera + semestre + paralelo) por periodo.
[Authorize(Roles = Sesion.Admin)]
public class AsignacionesController : Controller
{
    private readonly Db _db;

    public AsignacionesController(Db db) => _db = db;

    public async Task<IActionResult> Index(int? periodo)
    {
        var v = new AsignacionesVista { Periodos = await ConsultasTutorias.Periodos(_db) };
        v.IdPeriodo = ConsultasTutorias.Elegir(v.Periodos, periodo);
        if (v.IdPeriodo != null)
        {
            var cursos = await _db.ConsultarAsync(
                ConsultasTutorias.SelectAsignacion + " WHERE a.id_periodo = @p ORDER BY u.nombres, c.nombre, a.semestre, a.paralelo",
                ConsultasTutorias.MapearAsignacion, new NpgsqlParameter("p", v.IdPeriodo));
            v.Tutores = cursos.GroupBy(a => (a.IdUsuario, a.Tutor))
                .Select(g => new TutorAsignaciones { IdUsuario = g.Key.IdUsuario, Tutor = g.Key.Tutor, Cursos = g.ToList() })
                .ToList();
        }
        return View(v);
    }

    private async Task CargarListas()
    {
        static SelectListItem Item(NpgsqlDataReader r) => new() { Value = r.GetInt32(0).ToString(), Text = r.GetString(1) };
        ViewBag.Tutores = await _db.ConsultarAsync(
            "SELECT u.id_usuario, u.nombres FROM usuario u JOIN rol r ON r.id_rol = u.id_rol WHERE r.nombre = 'tutor' ORDER BY u.nombres", Item);
        ViewBag.Periodos = await _db.ConsultarAsync("SELECT id_periodo, nombre FROM periodo ORDER BY fecha_inicio DESC", Item);
        ViewBag.Carreras = await _db.ConsultarAsync("SELECT id_carrera, nombre FROM carrera WHERE activa ORDER BY nombre", Item);
    }

    public async Task<IActionResult> Crear(int? tutor, int? periodo)
    {
        await CargarListas();
        var activo = (await ConsultasTutorias.Periodos(_db)).FirstOrDefault(p => p.Activo)?.Id ?? 0;
        return View(new AsignacionForm { IdUsuario = tutor ?? 0, IdPeriodo = periodo ?? activo });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Crear(AsignacionForm f)
    {
        f.Paralelo = (f.Paralelo ?? "").Trim().ToUpperInvariant();
        if (f.IdUsuario <= 0) ModelState.AddModelError("", "Elige un tutor");
        if (f.IdPeriodo <= 0) ModelState.AddModelError("", "Elige un periodo");
        if (f.IdCarrera <= 0) ModelState.AddModelError("", "Elige una carrera");
        if (f.Semestre < 1 || f.Semestre > 10) ModelState.AddModelError("", "El semestre va de 1 a 10");
        if (!System.Text.RegularExpressions.Regex.IsMatch(f.Paralelo, "^[A-Z]{1,2}$"))
            ModelState.AddModelError("", "El paralelo es una letra (A, B, C...)");

        if (ModelState.IsValid)
        {
            try
            {
                await _db.EjecutarAsync(@"
                    INSERT INTO asignacion_tutoria (id_usuario, id_periodo, id_carrera, semestre, paralelo)
                    VALUES (@u, @p, @c, @s, @pa)",
                    new NpgsqlParameter("u", f.IdUsuario), new NpgsqlParameter("p", f.IdPeriodo),
                    new NpgsqlParameter("c", f.IdCarrera), new NpgsqlParameter("s", (short)f.Semestre),
                    new NpgsqlParameter("pa", f.Paralelo));
                TempData["Ok"] = "Curso asignado.";
                return RedirectToAction(nameof(Index), new { periodo = f.IdPeriodo });
            }
            catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.UniqueViolation)
            {
                ModelState.AddModelError("", "Ese tutor ya tiene ese curso en el periodo.");
            }
            catch (PostgresException ex)
            {
                ModelState.AddModelError("", ex.MessageText);
            }
        }
        await CargarListas();
        return View(f);
    }

    public async Task<IActionResult> Editar(int tutor, int periodo)
    {
        var cursos = await _db.ConsultarAsync(
            ConsultasTutorias.SelectAsignacion + " WHERE a.id_usuario = @u AND a.id_periodo = @p ORDER BY c.nombre, a.semestre, a.paralelo",
            ConsultasTutorias.MapearAsignacion, new NpgsqlParameter("u", tutor), new NpgsqlParameter("p", periodo));
        if (cursos.Count == 0) return RedirectToAction(nameof(Index), new { periodo });
        return View(new TutorAsignaciones { IdUsuario = tutor, Tutor = cursos[0].Tutor, Cursos = cursos });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Quitar(int id, int tutor, int periodo)
    {
        try
        {
            await _db.EjecutarAsync("DELETE FROM asignacion_tutoria WHERE id = @id", new NpgsqlParameter("id", id));
            TempData["Ok"] = "Curso quitado.";
        }
        catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.ForeignKeyViolation)
        {
            TempData["Error"] = "No se puede quitar: el tutor ya entregó documentos en ese curso.";
        }
        return RedirectToAction(nameof(Editar), new { tutor, periodo });
    }
}
