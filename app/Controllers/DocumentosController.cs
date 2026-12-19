using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Npgsql;
using NpgsqlTypes;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;
using RepositorioTutorias.Services;

namespace RepositorioTutorias.Controllers;

// Pantalla de administración de documentos. El tutor sube desde "Mis carpetas" (CarpetasController).
[Authorize(Roles = Sesion.Admin)]
public class DocumentosController : Controller
{
    private const int TamanoMaximo = 10 * 1024 * 1024; // 10 MB
    private const int PorPagina = 12; // 4 filas de 3 tarjetas

    private readonly Db _db;
    private readonly IWebHostEnvironment _env;

    public DocumentosController(Db db, IWebHostEnvironment env)
    {
        _db = db;
        _env = env;
    }

    private const string SelectDocumento = @"
        SELECT d.id_documento, d.titulo, d.nombre_archivo, d.ruta_archivo, d.tipo_archivo,
               d.tamano_bytes, d.fecha_subida, d.id_usuario, d.id_periodo, d.id_categoria,
               d.id_carrera, p.nombre, c.nombre, ca.nombre, u.nombres
        FROM documento d
        JOIN usuario u ON u.id_usuario = d.id_usuario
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
        NombreCarrera = r.GetString(13),
        NombreTutor = r.GetString(14)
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
    public async Task<IActionResult> Index(int? periodo, int? categoria, int? carrera, string? buscar, int pagina = 1)
    {
        if (pagina < 1) pagina = 1;
        buscar = string.IsNullOrWhiteSpace(buscar) ? null : buscar.Trim();
        var q = new NpgsqlParameter("q", NpgsqlDbType.Text) { Value = (object?)buscar ?? DBNull.Value };
        const string where = @" WHERE NOT d.anulado
                                  AND (@q::text IS NULL OR d.titulo ILIKE '%' || @q || '%' OR d.nombre_archivo ILIKE '%' || @q || '%'
                                       OR EXISTS (SELECT 1 FROM usuario t WHERE t.id_usuario = d.id_usuario AND t.nombres ILIKE '%' || @q || '%'))
                                  AND (@periodo IS NULL OR d.id_periodo = @periodo)
                                  AND (@categoria IS NULL OR d.id_categoria = @categoria)
                                  AND (@carrera IS NULL OR d.id_carrera = @carrera)";

        var total = (await _db.ConsultarAsync(
            "SELECT COUNT(*) FROM documento d" + where,
            r => r.GetInt64(0),
            ParamInt("periodo", periodo), ParamInt("categoria", categoria), ParamInt("carrera", carrera), q))[0];

        var totalPaginas = Math.Max(1, (int)Math.Ceiling(total / (double)PorPagina));
        if (pagina > totalPaginas) pagina = totalPaginas;

        var lista = await _db.ConsultarAsync(
            SelectDocumento + where + " ORDER BY d.fecha_subida DESC LIMIT @limite OFFSET @desde",
            Mapear,
            ParamInt("periodo", periodo), ParamInt("categoria", categoria), ParamInt("carrera", carrera),
            q.Clone(),
            new NpgsqlParameter("limite", PorPagina),
            new NpgsqlParameter("desde", (pagina - 1) * PorPagina));

        await CargarListas();
        ViewBag.Periodo = periodo;
        ViewBag.Categoria = categoria;
        ViewBag.Carrera = carrera;
        ViewBag.Buscar = buscar;
        ViewBag.Pagina = pagina;
        ViewBag.TotalPaginas = totalPaginas;
        ViewBag.Total = total;
        return View(lista);
    }

    // ---------- SUBIR ----------
    public async Task<IActionResult> Crear()
    {
        await CargarListas();
        return View(new Documento());
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequestSizeLimit(Archivos.LimiteSolicitud)]
    public async Task<IActionResult> Crear(Documento d, IFormFile? archivo)
    {
        // Estos campos los llena el controlador, no el formulario
        ModelState.Remove(nameof(Documento.NombreArchivo));
        ModelState.Remove(nameof(Documento.RutaArchivo));
        ModelState.Remove(nameof(Documento.TipoArchivo));

        string tipo = "";
        if (archivo == null || archivo.Length == 0)
            ModelState.AddModelError("archivo", "Seleccione un archivo");
        else
        {
            var ext = Path.GetExtension(archivo.FileName).ToLowerInvariant();
            tipo = ext.TrimStart('.').ToUpperInvariant();
            if (tipo is not ("PDF" or "DOCX" or "DOC" or "PPTX" or "PPT"))
                ModelState.AddModelError("archivo", "Solo se permiten archivos de Word, PDF o PowerPoint");

            if (archivo.Length > TamanoMaximo)
                ModelState.AddModelError("archivo", "El archivo supera el maximo de 10 MB");
        }

        if (ModelState.IsValid) await ValidarPeriodoCategoria(d);

        if (!ModelState.IsValid)
        {
            await CargarListas();
            return View(d);
        }

        // El contenido del archivo se guarda en la base (tabla documento_contenido)
        var bytes = await Archivos.Leer(archivo!);
        if (!Archivos.ContenidoValido(tipo, bytes))
        {
            ModelState.AddModelError("archivo", "El archivo no es un " + tipo + " válido");
            await CargarListas();
            return View(d);
        }
        try
        {
            await _db.EjecutarAsync(
                @"WITH nuevo AS (
                    INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo, tamano_bytes,
                                           id_usuario, id_periodo, id_categoria, id_carrera)
                    VALUES (@titulo, @nombre, @ruta, @tipo, @tamano, @usuario, @periodo, @categoria, @carrera)
                    RETURNING id_documento)
                  INSERT INTO documento_contenido (id_documento, contenido)
                  SELECT id_documento, @contenido FROM nuevo",
                new NpgsqlParameter("titulo", d.Titulo.Trim()),
                new NpgsqlParameter("nombre", Path.GetFileName(archivo!.FileName)),
                new NpgsqlParameter("ruta", Archivos.EnLaBase),
                new NpgsqlParameter("tipo", tipo),
                new NpgsqlParameter("tamano", bytes.Length),
                new NpgsqlParameter("usuario", d.IdUsuario),
                new NpgsqlParameter("periodo", d.IdPeriodo),
                new NpgsqlParameter("categoria", d.IdCategoria),
                new NpgsqlParameter("carrera", d.IdCarrera),
                new NpgsqlParameter("contenido", NpgsqlDbType.Bytea) { Value = bytes });
            TempData["Ok"] = "Documento subido";
            return RedirectToAction(nameof(Index));
        }
        catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.ForeignKeyViolation)
        {
            ModelState.AddModelError("", "Tutor, periodo, categoria o carrera no valido");
            await CargarListas();
            return View(d);
        }
    }

    // ---------- EDITAR (no cambia el archivo) ----------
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

    [HttpPost, ValidateAntiForgeryToken]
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

    // ---------- DESCARGAR y VER (vista previa) ----------
    private async Task<(byte[]? Bytes, string Nombre, string Tipo, string? Url)?> LeerArchivo(int id)
    {
        var lista = await _db.ConsultarAsync(
            "SELECT ruta_archivo, nombre_archivo, tipo_archivo, url_enlace FROM documento WHERE id_documento = @id AND NOT anulado",
            r => (Ruta: r.GetString(0), Nombre: r.GetString(1), Tipo: r.GetString(2), Url: r.IsDBNull(3) ? null : r.GetString(3)),
            new NpgsqlParameter("id", id));
        if (lista.Count == 0) return null;
        var d = lista[0];
        if (d.Tipo == Archivos.Enlace) return (null, d.Nombre, d.Tipo, d.Url);
        return (await ArchivosBd.Documento(_db, _env, id, d.Ruta), d.Nombre, d.Tipo, null);
    }

    public async Task<IActionResult> Descargar(int id)
    {
        var a = await LeerArchivo(id);
        if (a == null) return NotFound();
        if (a.Value.Url != null) return Redirect(a.Value.Url);
        if (a.Value.Bytes == null)
        {
            TempData["Error"] = "El archivo no se encuentra en el servidor";
            return RedirectToAction(nameof(Index));
        }
        return File(a.Value.Bytes, Archivos.TipoContenido(a.Value.Tipo), a.Value.Nombre);
    }

    public async Task<IActionResult> Ver(int id)
    {
        var a = await LeerArchivo(id);
        if (a?.Url != null) return Redirect(a.Value.Url);
        if (a?.Bytes == null) return NotFound();
        return File(a.Value.Bytes, Archivos.TipoContenido(a.Value.Tipo));
    }

    // ---------- MINIATURA de Word / PowerPoint ----------
    // Los .docx y .pptx son archivos ZIP; PowerPoint (y Word, si se marca "guardar miniatura")
    // guardan una imagen de la primera página en docProps/thumbnail.jpeg. Si no la traen,
    // la tarjeta muestra el ícono del tipo de archivo. Los PDF se dibujan en el navegador (PDF.js).
    [ResponseCache(Duration = 3600, Location = ResponseCacheLocation.Client)]
    public async Task<IActionResult> Miniatura(int id)
    {
        var a = await LeerArchivo(id);
        if (a?.Bytes == null || a.Value.Tipo is not ("DOCX" or "PPTX")) return NotFound();
        try
        {
            using var zip = new System.IO.Compression.ZipArchive(new MemoryStream(a.Value.Bytes));
            var entrada = zip.Entries.FirstOrDefault(e =>
                e.FullName.Equals("docProps/thumbnail.jpeg", StringComparison.OrdinalIgnoreCase) ||
                e.FullName.Equals("docProps/thumbnail.jpg", StringComparison.OrdinalIgnoreCase) ||
                e.FullName.Equals("docProps/thumbnail.png", StringComparison.OrdinalIgnoreCase));
            if (entrada == null || entrada.Length > 2 * 1024 * 1024) return NotFound();
            using var ms = new MemoryStream();
            await using (var st = entrada.Open()) await st.CopyToAsync(ms);
            return File(ms.ToArray(), entrada.FullName.EndsWith(".png", StringComparison.OrdinalIgnoreCase) ? "image/png" : "image/jpeg");
        }
        catch (InvalidDataException)
        {
            return NotFound();
        }
    }

    // ---------- ANULAR (borrado logico) ----------
          [HttpPost, ValidateAntiForgeryToken]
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