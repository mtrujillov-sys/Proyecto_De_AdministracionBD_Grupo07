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

    private Task<List<CarreraOpcion>> Carreras() =>
        _db.ConsultarAsync("SELECT id_carrera, nombre FROM carrera WHERE activa ORDER BY nombre",
            r => new CarreraOpcion { Id = r.GetInt32(0), Nombre = r.GetString(1) });

    private static NpgsqlParameter Texto(string nombre, string? valor) =>
        new(nombre, NpgsqlTypes.NpgsqlDbType.Text) { Value = string.IsNullOrWhiteSpace(valor) ? DBNull.Value : valor.Trim() };

    private static NpgsqlParameter Entero(string nombre, int? valor) =>
        new(nombre, NpgsqlTypes.NpgsqlDbType.Integer) { Value = valor is > 0 ? valor.Value : DBNull.Value };

    // Lista de tutores del periodo con búsqueda (nombre o correo) y filtro por carrera.
    // Se muestran como máximo 60 tutores; para el resto se usa el buscador.
    public async Task<IActionResult> Index(int? periodo, string? buscar, int? carrera)
    {
        var v = new AsignacionesVista
        {
            Periodos = await ConsultasTutorias.Periodos(_db),
            Buscar = buscar?.Trim(), Carrera = carrera is > 0 ? carrera : null,
            Carreras = await Carreras()
        };
        v.IdPeriodo = ConsultasTutorias.Elegir(v.Periodos, periodo);
        if (v.IdPeriodo != null)
        {
            const string filtro = @"
                FROM asignacion_tutoria a JOIN usuario u ON u.id_usuario = a.id_usuario
                WHERE a.id_periodo = @p
                  AND (@q::text IS NULL OR u.nombres ILIKE '%' || @q || '%' OR u.correo ILIKE '%' || @q || '%')
                  AND (@c::int IS NULL OR a.id_carrera = @c)";
            NpgsqlParameter[] Params() => new[] { new NpgsqlParameter("p", v.IdPeriodo), Texto("q", v.Buscar), Entero("c", v.Carrera) };

            v.TotalTutores = (int)(await _db.ConsultarAsync("SELECT COUNT(DISTINCT a.id_usuario)" + filtro,
                r => r.GetInt64(0), Params()))[0];

            // Primero se eligen los tutores (máximo 60) y luego se traen sus cursos del periodo
            var cursos = await _db.ConsultarAsync(
                ConsultasTutorias.SelectAsignacion + @"
                WHERE a.id_periodo = @p AND a.id_usuario IN (
                    SELECT id_usuario FROM (SELECT DISTINCT a.id_usuario, u.nombres" + filtro + @") t
                    ORDER BY nombres LIMIT " + AsignacionesVista.Maximo + @")
                  AND (@c::int IS NULL OR a.id_carrera = @c)
                ORDER BY u.nombres, c.nombre, a.semestre, a.paralelo",
                ConsultasTutorias.MapearAsignacion, Params());
            v.Tutores = cursos.GroupBy(a => (a.IdUsuario, a.Tutor))
                .Select(g => new TutorAsignaciones { IdUsuario = g.Key.IdUsuario, Tutor = g.Key.Tutor, Cursos = g.ToList() })
                .ToList();
        }
        return View(v);
    }

    // Buscador de tutores para "Asignar tutor": devuelve hasta 20 coincidencias (JSON).
    // Así no se carga una lista con miles de usuarios.
    public async Task<IActionResult> BuscarTutores(string? q, int? carrera)
    {
        var lista = await _db.ConsultarAsync(@"
            SELECT u.id_usuario, u.nombres, u.correo, COALESCE(ca.nombre, '')
            FROM usuario u
            JOIN rol r ON r.id_rol = u.id_rol AND r.nombre = 'tutor'
            LEFT JOIN carrera ca ON ca.id_carrera = u.id_carrera
            WHERE (@q::text IS NULL OR u.nombres ILIKE '%' || @q || '%' OR u.correo ILIKE '%' || @q || '%')
              AND (@c::int IS NULL OR u.id_carrera = @c
                   OR EXISTS (SELECT 1 FROM asignacion_tutoria x WHERE x.id_usuario = u.id_usuario AND x.id_carrera = @c))
            ORDER BY u.nombres
            LIMIT 20",
            r => new TutorEncontrado { Id = r.GetInt32(0), Nombre = r.GetString(1), Correo = r.GetString(2), Carrera = r.GetString(3) },
            Texto("q", q), Entero("c", carrera));
        return Json(lista);
    }

    // Nombre del tutor ya elegido (cuando se vuelve al formulario o se llega desde "Agregar curso")
    private async Task CargarTutorElegido(int idUsuario)
    {
        if (idUsuario <= 0) return;
        ViewBag.TutorElegido = (await _db.ConsultarAsync(@"
            SELECT u.id_usuario, u.nombres, u.correo, COALESCE(ca.nombre, '')
            FROM usuario u JOIN rol r ON r.id_rol = u.id_rol AND r.nombre = 'tutor'
            LEFT JOIN carrera ca ON ca.id_carrera = u.id_carrera
            WHERE u.id_usuario = @u",
            r => new TutorEncontrado { Id = r.GetInt32(0), Nombre = r.GetString(1), Correo = r.GetString(2), Carrera = r.GetString(3) },
            new NpgsqlParameter("u", idUsuario))).FirstOrDefault();
    }

    private async Task CargarListas()
    {
        static SelectListItem Item(NpgsqlDataReader r) => new() { Value = r.GetInt32(0).ToString(), Text = r.GetString(1) };
        ViewBag.CarrerasFiltro = await Carreras();
        ViewBag.Periodos = await _db.ConsultarAsync("SELECT id_periodo, nombre || CASE WHEN estado = 'ACTIVO' THEN ' (activo)' ELSE '' END FROM periodo ORDER BY fecha_inicio DESC", Item);
        ViewBag.Carreras = await _db.ConsultarAsync("SELECT id_carrera, nombre FROM carrera WHERE activa ORDER BY nombre", Item);
    }

    public async Task<IActionResult> Crear(int? tutor, int? periodo)
    {
        await CargarListas();
        await CargarTutorElegido(tutor ?? 0);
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
        await CargarTutorElegido(f.IdUsuario);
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
