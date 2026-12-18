using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Npgsql;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;

namespace RepositorioTutorias.Controllers;

// Seguimiento paso a paso: Periodo › Carrera › Semestre y paralelo › Tutor › carpetas del tutor.
// El coordinador de carrera tiene su carrera fija, así que se salta ese paso.
[Authorize(Roles = Sesion.Admin + "," + Sesion.Coordinadores)]
public class SeguimientoController : Controller
{
    private readonly Db _db;

    public SeguimientoController(Db db) => _db = db;

    private static NpgsqlParameter P(string n, object v) => new(n, v);

    public async Task<IActionResult> Index(int? periodo, int? carrera, int? semestre, string? paralelo, int? tutor)
    {
        var v = new SeguimientoVista();

        // Carrera fija del coordinador (si tiene una registrada)
        int? carreraFija = null;
        string? nombreFija = null;
        if (User.EsCoordinador())
        {
            var mia = await _db.ConsultarAsync(
                "SELECT c.id_carrera, c.nombre FROM usuario u JOIN carrera c ON c.id_carrera = u.id_carrera WHERE u.id_usuario = @u",
                r => (Id: r.GetInt32(0), Nombre: r.GetString(1)), P("u", User.Id()));
            if (mia.Count > 0) { carreraFija = mia[0].Id; nombreFija = mia[0].Nombre; carrera = carreraFija; }
        }
        var totalPasos = carreraFija == null ? 4 : 3;

        // Nombres para los pasos ya elegidos
        var periodoNombre = periodo == null ? null : (await _db.ConsultarAsync(
            "SELECT nombre FROM periodo WHERE id_periodo = @p", r => r.GetString(0), P("p", periodo))).FirstOrDefault();
        if (periodoNombre == null) periodo = null;
        var carreraNombre = nombreFija ?? (carrera == null ? null : (await _db.ConsultarAsync(
            "SELECT nombre FROM carrera WHERE id_carrera = @c", r => r.GetString(0), P("c", carrera))).FirstOrDefault());
        if (carreraNombre == null) carrera = null;
        if (semestre == null || string.IsNullOrEmpty(paralelo)) { semestre = null; paralelo = null; }

        string Url_(object valores) => Url.Action(nameof(Index), valores)!;

        // Pasos (migas)
        int pasoActual = periodo == null ? 1 : carrera == null ? 2 : semestre == null ? 3 : 4;
        v.Pasos.Add(new PasoSeguimiento
        {
            Texto = periodoNombre ?? "Periodo",
            Estado = pasoActual == 1 ? "actual" : "hecho",
            Url = Url_(new { })
        });
        v.Pasos.Add(new PasoSeguimiento
        {
            Texto = carreraNombre ?? "Carrera",
            Estado = carreraFija != null ? "fijo" : pasoActual == 2 ? "actual" : pasoActual > 2 ? "hecho" : "pendiente",
            Url = carreraFija == null && pasoActual > 2 ? Url_(new { periodo }) : null
        });
        v.Pasos.Add(new PasoSeguimiento
        {
            Texto = semestre == null ? "Semestre y paralelo" : $"{Textos.Ordinal(semestre.Value)} semestre · {paralelo}",
            Estado = pasoActual == 3 ? "actual" : pasoActual > 3 ? "hecho" : "pendiente",
            Url = pasoActual > 3 ? Url_(new { periodo, carrera }) : null
        });

        // ---- Paso 1: periodo ----
        if (periodo == null)
        {
            v.Subtitulo = $"Paso 1 de {totalPasos} · Elige el periodo.";
            v.Pasos.Add(new PasoSeguimiento { Texto = "Tutor" });
            foreach (var p in await ConsultasTutorias.Periodos(_db))
                v.Opciones.Add(new OpcionSeguimiento
                {
                    Titulo = p.Nombre, Icono = "calendar",
                    Detalle = p.Activo ? "Periodo actual" : "Periodo cerrado",
                    Url = Url_(new { periodo = p.Id })
                });
            return View(v);
        }

        // ---- Paso 2: carrera (solo administrador) ----
        if (carrera == null)
        {
            v.Subtitulo = "Paso 2 de 4 · Elige la carrera.";
            v.Pasos.Add(new PasoSeguimiento { Texto = "Tutor" });
            var carreras = await _db.ConsultarAsync(@"
                SELECT c.id_carrera, c.nombre, COUNT(DISTINCT a.id_usuario)
                FROM carrera c
                LEFT JOIN asignacion_tutoria a ON a.id_carrera = c.id_carrera AND a.id_periodo = @p
                WHERE c.activa
                GROUP BY c.id_carrera, c.nombre
                ORDER BY COUNT(DISTINCT a.id_usuario) = 0, c.nombre",
                r => (Id: r.GetInt32(0), Nombre: r.GetString(1), Tutores: r.GetInt64(2)), P("p", periodo));
            foreach (var c in carreras)
                v.Opciones.Add(new OpcionSeguimiento
                {
                    Titulo = c.Nombre, Icono = "school",
                    Detalle = c.Tutores == 0 ? "Sin tutores asignados" : $"{c.Tutores} tutor{(c.Tutores == 1 ? "" : "es")}",
                    Url = c.Tutores == 0 ? null : Url_(new { periodo, carrera = c.Id })
                });
            return View(v);
        }

        v.CarreraFija = nombreFija;

        // ---- Paso 3: semestre y paralelo ----
        if (semestre == null)
        {
            v.Subtitulo = $"Paso {totalPasos - 1} de {totalPasos} · Elige el semestre y el paralelo.";
            v.Pasos.Add(new PasoSeguimiento { Texto = "Tutor" });
            var cursos = await _db.ConsultarAsync(@"
                SELECT semestre, paralelo, COUNT(DISTINCT id_usuario)
                FROM asignacion_tutoria WHERE id_periodo = @p AND id_carrera = @c
                GROUP BY semestre, paralelo ORDER BY semestre, paralelo",
                r => (S: (int)r.GetInt16(0), Pa: r.GetString(1), T: r.GetInt64(2)), P("p", periodo), P("c", carrera));
            foreach (var c in cursos)
                v.Opciones.Add(new OpcionSeguimiento
                {
                    Titulo = $"{Textos.Ordinal(c.S)} semestre · Paralelo {c.Pa}", Icono = "users",
                    Detalle = $"{c.T} tutor{(c.T == 1 ? "" : "es")}",
                    Url = Url_(new { periodo, carrera, semestre = c.S, paralelo = c.Pa })
                });
            return View(v);
        }

        // ---- Paso 4: tutor ----
        var asignaciones = await _db.ConsultarAsync(
            ConsultasTutorias.SelectAsignacion +
            " WHERE a.id_periodo = @p AND a.id_carrera = @c AND a.semestre = @s AND a.paralelo = @pa ORDER BY u.nombres",
            ConsultasTutorias.MapearAsignacion,
            P("p", periodo), P("c", carrera), P("s", (short)semestre), P("pa", paralelo!));
        var elegida = asignaciones.FirstOrDefault(a => a.IdUsuario == tutor);

        if (elegida == null)
        {
            v.Subtitulo = $"Paso {totalPasos} de {totalPasos} · Elige el tutor.";
            v.Pasos.Add(new PasoSeguimiento { Texto = "Tutor", Estado = "actual" });
            foreach (var a in asignaciones)
            {
                var carpetas = await ConsultasTutorias.CarpetasDe(_db, a);
                v.Opciones.Add(new OpcionSeguimiento
                {
                    Titulo = a.Tutor, Icono = "user",
                    Detalle = $"{carpetas.Count(c => c.Entregada)} de {carpetas.Count} carpetas entregadas",
                    Url = Url_(new { periodo, carrera, semestre, paralelo, tutor = a.IdUsuario })
                });
            }
            return View(v);
        }

        // ---- Carpetas del tutor ----
        v.Pasos.Add(new PasoSeguimiento { Texto = elegida.Tutor, Estado = "hecho", Url = null });
        foreach (var p in v.Pasos) if (p.Estado == "actual") p.Estado = "hecho";
        v.Pasos[2].Url = Url_(new { periodo, carrera, semestre, paralelo });
        v.Titulo = elegida.Tutor;
        v.Subtitulo = $"{elegida.Carrera} · {elegida.Curso} · Periodo {elegida.Periodo}";
        v.Asignacion = elegida;
        v.Carpetas = await ConsultasTutorias.CarpetasDe(_db, elegida);
        return View(v);
    }
}
