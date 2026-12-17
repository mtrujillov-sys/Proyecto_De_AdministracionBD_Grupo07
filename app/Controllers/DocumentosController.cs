using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Npgsql;
using NpgsqlTypes;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;
using RepositorioTutorias.Services;

namespace RepositorioTutorias.Controllers;

public class DocumentosController : Controller
{
    private const int PorPagina = 10;

    private readonly Db _db;
    private readonly IWebHostEnvironment _env;

    private readonly Services.AlmacenArchivos _almacen;

    public DocumentosController(Db db, IWebHostEnvironment env, Services.AlmacenArchivos almacen)
    {
        _almacen = almacen;
        _db = db;
        _env = env;
    }

    private const string SelectDocumento = @"
        SELECT d.id_documento, d.titulo, d.nombre_archivo, d.ruta_archivo, d.tipo_archivo,
               d.tamano_bytes, d.fecha_subida, d.id_usuario, d.id_periodo, d.id_categoria,
               d.id_carrera, p.nombre, c.nombre, ca.nombre
        FROM documento d
        JOIN periodo p ON p.id_periodo = d.id_periodo
        JOIN categoria_documental c ON c.id_categoria = d.id_categoria
        JOIN carrera ca ON ca.id_carrera = d.id_carrera";

    private static Documento Mapear(NpgsqlDataReader r) => new()
    {
        IdDocumento = r.GetInt32(0),
        Titulo = r.GetString(1),
        NombreArchivo = r.GetString(2),
        RutaArchivo = r.GetString(3),
        TipoArchivo = r.GetString(4),
        TamanoBytes = r.GetInt32(5),
        FechaSubida = r.GetDateTime(6),
        IdUsuario = r.GetInt32(7),
        IdPeriodo = r.GetInt32(8),
        IdCategoria = r.GetInt32(9),
        IdCarrera = r.GetInt32(10),
        NombrePeriodo = r.GetString(11),
        NombreCategoria = r.GetString(12),
        NombreCarrera = r.GetString(13)
    };

    private static NpgsqlParameter ParamInt(string nombre, int? valor) =>
        new(nombre, NpgsqlDbType.Integer) { Value = (object?)valor ?? DBNull.Value };

    // Llena los menus desplegables
    private async Task CargarListas()
    {
        static SelectListItem Item(NpgsqlDataReader r) =>
            new() { Value = r.GetInt32(0).ToString(), Text = r.GetString(1) };

        ViewBag.Periodos = await _db.ConsultarAsync("SELECT id_periodo, nombre FROM periodo ORDER BY nombre", Item);
        ViewBag.Categorias = await _db.ConsultarAsync("SELECT id_categoria, nombre FROM categoria_documental ORDER BY nombre", Item);
        ViewBag.Carreras = await _db.ConsultarAsync("SELECT id_carrera, nombre FROM carrera ORDER BY nombre", Item);
        ViewBag.Tutores = await _db.ConsultarAsync( "SELECT id_usuario, nombres FROM usuario WHERE id_rol = (SELECT id_rol FROM rol WHERE nombre = 'tutor') ORDER BY nombres", Item);
    }

    // Reglas: periodo ACTIVO y categoria habilitada para ese periodo
    private async Task ValidarPeriodoCategoria(Documento d)
    {
        var estados = await _db.ConsultarAsync(
            "SELECT estado FROM periodo WHERE id_periodo = @p",
            r => r.GetString(0),
            new NpgsqlParameter("p", d.IdPeriodo));
        if (estados.Count > 0 && estados[0] == "CERRADO")
            ModelState.AddModelError("IdPeriodo", "El periodo esta CERRADO y no recibe documentos");

        var habilitada = await _db.ConsultarAsync(
            "SELECT 1 FROM periodo_categoria WHERE id_periodo = @p AND id_categoria = @c",
            r => r.GetInt32(0),
            new NpgsqlParameter("p", d.IdPeriodo),
            new NpgsqlParameter("c", d.IdCategoria));
        if (habilitada.Count == 0)
            ModelState.AddModelError("IdCategoria", "La categoria no esta habilitada para ese periodo");
    }

    // ---------- LISTA con filtros y paginacion ----------
    [Authorize(Roles = "administrador general,coordinador de carrera,coordinador de area")]
    public async Task<IActionResult> Index(int? periodo, int? categoria, int? carrera, int pagina = 1)
    {
        if (pagina < 1) pagina = 1;
        const string where = @" WHERE NOT d.anulado
                                  AND (@periodo IS NULL OR d.id_periodo = @periodo)
                                  AND (@categoria IS NULL OR d.id_categoria = @categoria)
                                  AND (@carrera IS NULL OR d.id_carrera = @carrera)";

        var total = (await _db.ConsultarAsync(
            "SELECT COUNT(*) FROM documento d" + where,
            r => r.GetInt64(0),
            ParamInt("periodo", periodo), ParamInt("categoria", categoria), ParamInt("carrera", carrera)))[0];

        var totalPaginas = Math.Max(1, (int)Math.Ceiling(total / (double)PorPagina));
        if (pagina > totalPaginas) pagina = totalPaginas;

        var lista = await _db.ConsultarAsync(
            SelectDocumento + where + " ORDER BY d.fecha_subida DESC LIMIT @limite OFFSET @desde",
            Mapear,
            ParamInt("periodo", periodo), ParamInt("categoria", categoria), ParamInt("carrera", carrera),
            new NpgsqlParameter("limite", PorPagina),
            new NpgsqlParameter("desde", (pagina - 1) * PorPagina));

        await CargarListas();
        ViewBag.Periodo = periodo;
        ViewBag.Categoria = categoria;
        ViewBag.Carrera = carrera;
        ViewBag.Pagina = pagina;
        ViewBag.TotalPaginas = totalPaginas;
        ViewBag.Total = total;
        return View(lista);
    }

    // ---------- SUBIR ----------
    [Authorize(Roles = "administrador general,coordinador de carrera,coordinador de area")]
    public async Task<IActionResult> Crear()
    {
        await CargarListas();
        return View(new Documento());
    }

    [HttpPost]
    [Authorize(Roles = "administrador general,coordinador de carrera,coordinador de area")]
    public async Task<IActionResult> Crear(Documento d, IFormFile? archivo)
    {
        // Estos campos los llena el controlador, no el formulario
        ModelState.Remove(nameof(Documento.NombreArchivo));
        ModelState.Remove(nameof(Documento.RutaArchivo));
        ModelState.Remove(nameof(Documento.TipoArchivo));

        var tipo = await ValidadorArchivo.TipoValidoAsync(archivo);
        if (tipo == null)
            ModelState.AddModelError("archivo", "Seleccione un archivo PDF o DOCX válido, de hasta 10 MB");

        if (ModelState.IsValid) await ValidarPeriodoCategoria(d);

        if (!ModelState.IsValid)
        {
            await CargarListas();
            return View(d);
        }

        string ruta;
        try
        {
            ruta = await _almacen.GuardarAsync(archivo!);
        }
        catch (HttpRequestException)
        {
            ModelState.AddModelError("", "No se pudo guardar el archivo. Intente de nuevo");
            await CargarListas();
            return View(d);
        }

        try
        {
            await _db.EjecutarAsync(
                @"INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, ruta_storage, tipo_archivo, tamano_bytes,
                                         id_usuario, id_periodo, id_categoria, id_carrera)
                  VALUES (@titulo, @nombre, @ruta, @ruta, @tipo, @tamano, @usuario, @periodo, @categoria, @carrera)",
                new NpgsqlParameter("titulo", d.Titulo.Trim()),
                new NpgsqlParameter("nombre", Path.GetFileName(archivo!.FileName)),
                new NpgsqlParameter("ruta", ruta),
                new NpgsqlParameter("tipo", tipo),
                new NpgsqlParameter("tamano", (int)archivo.Length),
                new NpgsqlParameter("usuario", d.IdUsuario),
                new NpgsqlParameter("periodo", d.IdPeriodo),
                new NpgsqlParameter("categoria", d.IdCategoria),
                new NpgsqlParameter("carrera", d.IdCarrera));
            TempData["Ok"] = "Documento subido";
            return RedirectToAction(nameof(Index));
        }
        catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.ForeignKeyViolation)
        {
            await _almacen.EliminarAsync(ruta);
            ModelState.AddModelError("", "Tutor, periodo, categoria o carrera no valido");
            await CargarListas();
            return View(d);
        }
    }

    // ---------- EDITAR (no cambia el archivo) ----------
    [Authorize(Roles = "administrador general,coordinador de carrera,coordinador de area")]
    public async Task<IActionResult> Editar(int id)
    {
        var lista = await _db.ConsultarAsync(
            SelectDocumento + " WHERE d.id_documento = @id",
            Mapear,
            new NpgsqlParameter("id", id));
        if (lista.Count == 0) return NotFound();
        await CargarListas();
        return View(lista[0]);
    }

    [HttpPost]
    [Authorize(Roles = "administrador general,coordinador de carrera,coordinador de area")]
    public async Task<IActionResult> Editar(Documento d)
    {
        ModelState.Remove(nameof(Documento.NombreArchivo));
        ModelState.Remove(nameof(Documento.RutaArchivo));
        ModelState.Remove(nameof(Documento.TipoArchivo));

        if (ModelState.IsValid) await ValidarPeriodoCategoria(d);

        if (!ModelState.IsValid)
        {
            await CargarListas();
            return View(d);
        }

        try
        {
            var filas = await _db.EjecutarAsync(
                @"UPDATE documento SET titulo = @titulo, id_usuario = @usuario, id_periodo = @periodo,
                                       id_categoria = @categoria, id_carrera = @carrera
                  WHERE id_documento = @id",
                new NpgsqlParameter("titulo", d.Titulo.Trim()),
                new NpgsqlParameter("usuario", d.IdUsuario),
                new NpgsqlParameter("periodo", d.IdPeriodo),
                new NpgsqlParameter("categoria", d.IdCategoria),
                new NpgsqlParameter("carrera", d.IdCarrera),
                new NpgsqlParameter("id", d.IdDocumento));
            if (filas == 0) return NotFound();
            TempData["Ok"] = "Documento actualizado";
            return RedirectToAction(nameof(Index));
        }
        catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.ForeignKeyViolation)
        {
            ModelState.AddModelError("", "Tutor, periodo, categoria o carrera no valido");
            await CargarListas();
            return View(d);
        }
    }

    // ---------- DESCARGAR Y VER (con control de acceso) ----------
    private record Acceso(string Ruta, string Nombre, string Tipo, bool Permitido);

    // Quien puede abrir un documento: el administrador general, el tutor que lo subio
    // y los coordinadores de la carrera a la que pertenece el documento.
    private async Task<Acceso?> BuscarConAcceso(int id)
    {
        var lista = await _db.ConsultarAsync(
            @"SELECT ruta_archivo, nombre_archivo, tipo_archivo, id_usuario, id_carrera
              FROM documento WHERE id_documento = @id AND NOT anulado",
            r => new { Ruta = r.GetString(0), Nombre = r.GetString(1), Tipo = r.GetString(2),
                       IdUsuario = r.GetInt32(3), IdCarrera = r.GetInt32(4) },
            new NpgsqlParameter("id", id));
        if (lista.Count == 0) return null;
        var d = lista[0];

        if (!int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var yo))
            return new Acceso(d.Ruta, d.Nombre, d.Tipo, false);

        var permitido = User.IsInRole("administrador general")
                        || (User.IsInRole("tutor") && d.IdUsuario == yo);

        if (!permitido && (User.IsInRole("coordinador de carrera") || User.IsInRole("coordinador de area")))
        {
            var mia = await _db.ConsultarAsync(
                "SELECT id_carrera FROM usuario WHERE id_usuario = @u AND id_carrera IS NOT NULL",
                r => r.GetInt32(0),
                new NpgsqlParameter("u", yo));
            permitido = mia.Count > 0 && mia[0] == d.IdCarrera;
        }
        return new Acceso(d.Ruta, d.Nombre, d.Tipo, permitido);
    }

    public async Task<IActionResult> Descargar(int id)
    {
        var a = await BuscarConAcceso(id);
        if (a == null) return NotFound();
        if (!a.Permitido) return Forbid();

        var contenido = await _almacen.LeerAsync(a.Ruta);
        if (contenido == null)
        {
            TempData["Error"] = "El archivo no se encuentra en el servidor";
            return User.IsInRole("tutor")
                ? RedirectToAction("Index", "Tutor")
                : RedirectToAction(nameof(Index));
        }
        return File(contenido, "application/octet-stream", a.Nombre);
    }

    // Vista previa dentro de la pagina (solo PDF; un Word no se puede mostrar en el navegador)
    public async Task<IActionResult> Ver(int id)
    {
        var a = await BuscarConAcceso(id);
        if (a == null) return NotFound();
        if (!a.Permitido) return Forbid();
        if (a.Tipo != "PDF") return BadRequest("Solo se puede previsualizar un PDF");

        var contenido = await _almacen.LeerAsync(a.Ruta);
        if (contenido == null) return NotFound();
        Response.Headers["X-Content-Type-Options"] = "nosniff";
        return File(contenido, "application/pdf");
    }

    // ---------- ANULAR (borrado logico) ----------
    [HttpPost]
    [Authorize(Roles = "administrador general,coordinador de carrera,coordinador de area")]
    public async Task<IActionResult> Eliminar(int id)
    {
        try
        {
            await _db.EjecutarAsync(
                "CALL sp_anular_documento(@id, @motivo)",
                new NpgsqlParameter("id", id),
                new NpgsqlParameter("motivo", "Anulado desde la aplicacion"));
            TempData["Ok"] = "Documento anulado";
        }
        catch (PostgresException ex)
        {
            TempData["Error"] = ex.MessageText;
        }
        return RedirectToAction(nameof(Index));
    }
}