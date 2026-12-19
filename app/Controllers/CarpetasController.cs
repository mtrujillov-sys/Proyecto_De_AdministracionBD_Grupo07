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

        var existe = await _db.ConsultarAsync("SELECT 1 FROM periodo WHERE id_periodo = @p",
            r => r.GetInt32(0), new NpgsqlParameter("p", periodo));
        if (existe.Count == 0) return NotFound();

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
    private static readonly string[] GruposDocumento = { "WORD", "PDF", "POWERPOINT", Archivos.Enlace };

    private async Task<SubirDocumentoVista?> CargarSubida(int asignacion, int carpeta)
    {
        var a = await ConsultasTutorias.Asignacion(_db, asignacion);
        if (a == null || a.IdUsuario != User.Id()) return null;
        var c = (await ConsultasTutorias.CarpetasDe(_db, a)).FirstOrDefault(x => x.Id == carpeta);
        if (c == null) return null;
        var estado = await _db.ConsultarAsync("SELECT estado FROM periodo WHERE id_periodo = @p",
            r => r.GetString(0), new NpgsqlParameter("p", a.IdPeriodo));
        return new SubirDocumentoVista
        {
            Asignacion = a, Carpeta = c, PeriodoActivo = estado.FirstOrDefault() == "ACTIVO",
            Tipo = new TipoSubidaVista { Grupos = GruposDocumento, Grande = true }
        };
    }

    private IActionResult VolverACarpetas(AsignacionTutoria a) =>
        RedirectToAction(nameof(Index), new { periodo = a.IdPeriodo, asignacion = a.Id });

    [Authorize(Roles = Sesion.Tutor)]
    public async Task<IActionResult> Subir(int asignacion, int carpeta)
    {
        var v = await CargarSubida(asignacion, carpeta);
        if (v == null) return NotFound();
        if (!v.PeriodoActivo)
        {
            TempData["Error"] = "El periodo está cerrado: ya no se pueden subir ni cambiar documentos.";
            return VolverACarpetas(v.Asignacion);
        }
        return View(v);
    }

    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Tutor)]
    [RequestSizeLimit(Archivos.LimiteSolicitud)]
    public async Task<IActionResult> Subir(int asignacion, int carpeta, string? tipo, IFormFile? archivo, string? enlace)
    {
        var v = await CargarSubida(asignacion, carpeta);
        if (v == null) return NotFound();
        v.Tipo.Elegido = (tipo ?? "").ToUpperInvariant();
        v.Tipo.Enlace = enlace;
        if (!v.PeriodoActivo)
        {
            TempData["Error"] = "El periodo está cerrado: ya no se pueden subir ni cambiar documentos.";
            return VolverACarpetas(v.Asignacion);
        }

        var (subida, error) = Archivos.ValidarSubida(tipo, archivo, enlace, GruposDocumento);
        if (error != null) { v.Error = error; return View(v); }

        var bytes = subida!.Archivo == null ? null : await Archivos.Leer(subida.Archivo);
        if (bytes != null && !Archivos.ContenidoValido(subida.Tipo, bytes))
        {
            v.Error = $"El archivo no es un {subida.Tipo} válido. Revisa que no sea otro tipo de archivo con la extensión cambiada.";
            return View(v);
        }
        try
        {
            // El documento y su contenido (si es archivo) se guardan juntos en una sola sentencia
            var a = v.Asignacion;
            var id = (await _db.ConsultarAsync(@"
                WITH nuevo AS (
                    INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo, tamano_bytes,
                                           id_usuario, id_periodo, id_categoria, id_carrera,
                                           asignacion_id, periodo_categoria_id, url_enlace)
                    VALUES (@titulo, @nombre, @ruta, @tipo, @tamano, @u, @p, @cat, @car, @a, @pc, @url)
                    RETURNING id_documento),
                contenido AS (
                    INSERT INTO documento_contenido (id_documento, contenido)
                    SELECT id_documento, @contenido FROM nuevo WHERE @contenido IS NOT NULL)
                SELECT id_documento FROM nuevo",
                r => r.GetInt32(0),
                new NpgsqlParameter("titulo", $"{v.Carpeta.Nombre} · {a.Corto}"),
                new NpgsqlParameter("nombre", subida.NombreArchivo),
                new NpgsqlParameter("ruta", subida.Url != null ? Archivos.EsEnlace : Archivos.EnLaBase),
                new NpgsqlParameter("tipo", subida.Tipo),
                new NpgsqlParameter("tamano", bytes?.Length ?? 0),
                new NpgsqlParameter("u", a.IdUsuario),
                new NpgsqlParameter("p", a.IdPeriodo),
                new NpgsqlParameter("cat", v.Carpeta.IdCategoria),
                new NpgsqlParameter("car", a.IdCarrera),
                new NpgsqlParameter("a", a.Id),
                new NpgsqlParameter("pc", v.Carpeta.Id),
                new NpgsqlParameter("url", NpgsqlTypes.NpgsqlDbType.Varchar) { Value = (object?)subida.Url ?? DBNull.Value },
                new NpgsqlParameter("contenido", NpgsqlTypes.NpgsqlDbType.Bytea) { Value = (object?)bytes ?? DBNull.Value }))[0];

            // Si ya había un documento en la carpeta, el nuevo lo reemplaza (el anterior queda anulado)
            if (v.Carpeta.IdDocumento != null)
                await _db.EjecutarAsync("CALL sp_anular_documento(@id, @motivo)",
                    new NpgsqlParameter("id", v.Carpeta.IdDocumento.Value),
                    new NpgsqlParameter("motivo", "Reemplazado por el tutor"));
            return RedirectToAction(nameof(Entregado), new { id });
        }
        catch (PostgresException ex)
        {
            v.Error = ex.MessageText;   // p. ej. "No se pueden subir documentos a un periodo cerrado"
            return View(v);
        }
    }

    // ---------- TUTOR: borrar lo que subió (solo con el periodo activo) ----------
    [HttpPost, ValidateAntiForgeryToken, Authorize(Roles = Sesion.Tutor)]
    public async Task<IActionResult> Borrar(int id)
    {
        var docs = await _db.ConsultarAsync(@"
            SELECT d.asignacion_id, p.estado
            FROM documento d JOIN periodo p ON p.id_periodo = d.id_periodo
            WHERE d.id_documento = @id AND d.id_usuario = @u AND NOT d.anulado AND d.asignacion_id IS NOT NULL",
            r => (Asignacion: r.GetInt32(0), Estado: r.GetString(1)),
            new NpgsqlParameter("id", id), new NpgsqlParameter("u", User.Id()));
        if (docs.Count == 0) return NotFound();
        var a = await ConsultasTutorias.Asignacion(_db, docs[0].Asignacion);
        if (a == null) return NotFound();

        if (docs[0].Estado != "ACTIVO")
            TempData["Error"] = "El periodo está cerrado: ya no se puede borrar el documento.";
        else
        {
            await _db.EjecutarAsync("CALL sp_anular_documento(@id, @motivo)",
                new NpgsqlParameter("id", id), new NpgsqlParameter("motivo", "Borrado por el tutor"));
            TempData["Ok"] = "Documento borrado. La carpeta quedó pendiente para que subas el correcto.";
        }
        return VolverACarpetas(a);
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
            @"SELECT d.nombre_archivo, d.tipo_archivo, d.id_usuario, d.ruta_archivo, d.url_enlace, d.id_carrera
              FROM documento d WHERE d.id_documento = @id AND NOT d.anulado",
            r => (Nombre: r.GetString(0), Tipo: r.GetString(1), Usuario: r.GetInt32(2), Ruta: r.GetString(3),
                  Url: r.IsDBNull(4) ? null : r.GetString(4), Carrera: r.GetInt32(5)),
            new NpgsqlParameter("id", id));
        if (docs.Count == 0) return NotFound();
        var d = docs[0];
        if (User.EsTutor() && d.Usuario != User.Id()) return Forbid();

        // El coordinador solo ve los documentos de su carrera (si tiene una registrada)
        if (User.EsCoordinador())
        {
            var suya = await _db.ConsultarAsync(
                "SELECT id_carrera FROM usuario WHERE id_usuario = @u AND id_carrera IS NOT NULL",
                r => r.GetInt32(0), new NpgsqlParameter("u", User.Id()));
            if (suya.Count > 0 && suya[0] != d.Carrera) return Forbid();
        }
        if (d.Tipo == Archivos.Enlace && d.Url != null) return Redirect(d.Url);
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
