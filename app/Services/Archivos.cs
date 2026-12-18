namespace RepositorioTutorias.Services;

// Validación de archivos y enlaces subidos (documentos y formatos).
public static class Archivos
{
    public const int TamanoMaximo = 10 * 1024 * 1024; // 10 MB

    // Devuelve el tipo (PDF, DOCX...) o un mensaje de error.
    public static (string? Tipo, string? Error) Validar(IFormFile? archivo, params string[] permitidos)
    {
        if (archivo == null || archivo.Length == 0) return (null, "Elige un archivo");
        var tipo = Path.GetExtension(archivo.FileName).TrimStart('.').ToUpperInvariant();
        if (!permitidos.Contains(tipo))
            return (null, "Solo se permiten archivos " + string.Join(" o ", permitidos));
        if (archivo.Length > TamanoMaximo) return (null, "El archivo supera el máximo de 10 MB");
        return (tipo, null);
    }

    // Comprueba que el contenido corresponda al tipo (no basta con la extensión:
    // un .txt renombrado a .pdf se rechaza porque no empieza con la firma de un PDF).
    public static bool ContenidoValido(string tipo, byte[] b)
    {
        static bool Empieza(byte[] x, params byte[] firma) => x.Take(firma.Length).SequenceEqual(firma);
        return tipo switch
        {
            "PDF" => Empieza(b, 0x25, 0x50, 0x44, 0x46),           // %PDF
            "DOCX" or "PPTX" or "XLSX" => Empieza(b, 0x50, 0x4B, 0x03, 0x04),
            "DOC" or "PPT" or "XLS" => Empieza(b, 0xD0, 0xCF, 0x11, 0xE0),           // Word antiguo
            _ => false
        };
    }

    // Guarda el archivo con un nombre único y devuelve la ruta relativa a wwwroot.
    public static async Task<string> Guardar(IWebHostEnvironment env, IFormFile archivo, string subcarpeta)
    {
        var carpeta = Path.Combine(env.WebRootPath, "uploads", subcarpeta);
        Directory.CreateDirectory(carpeta);
        var nombre = Guid.NewGuid() + Path.GetExtension(archivo.FileName).ToLowerInvariant();
        await using (var stream = File.Create(Path.Combine(carpeta, nombre)))
            await archivo.CopyToAsync(stream);
        return $"uploads/{subcarpeta}/{nombre}";
    }

    // Lee el archivo subido en memoria (máximo 10 MB) para guardarlo en la base
    public static async Task<byte[]> Leer(IFormFile archivo)
    {
        using var ms = new MemoryStream();
        await archivo.CopyToAsync(ms);
        return ms.ToArray();
    }

    // Marca que se pone en ruta_archivo cuando el contenido está en la base
    public const string EnLaBase = "bd";

    // Marca que se pone en ruta_archivo cuando es un enlace (la dirección va en url_enlace)
    public const string EsEnlace = "enlace";
    public const string Enlace = "ENLACE";

    // Lo que el usuario elige en "¿Qué vas a subir?" y las extensiones de cada opción
    public static readonly Dictionary<string, string[]> Grupos = new()
    {
        ["WORD"] = new[] { "DOCX", "DOC" },
        ["PDF"] = new[] { "PDF" },
        ["POWERPOINT"] = new[] { "PPTX", "PPT" },
        ["EXCEL"] = new[] { "XLSX" },
        [Enlace] = Array.Empty<string>()
    };

    public static readonly Dictionary<string, string> NombreGrupo = new()
    {
        ["WORD"] = "Word", ["PDF"] = "PDF", ["POWERPOINT"] = "PowerPoint", ["EXCEL"] = "Excel", [Enlace] = "Enlace"
    };

    // Resultado de validar una subida: archivo (tipo + bytes) o enlace (url)
    public record Subida(string Tipo, IFormFile? Archivo, string? Url, string NombreArchivo);

    // Valida lo que se sube según la opción elegida. Devuelve la subida o un mensaje de error.
    public static (Subida? Subida, string? Error) ValidarSubida(string? grupo, IFormFile? archivo, string? enlace, params string[] gruposPermitidos)
    {
        grupo = (grupo ?? "").Trim().ToUpperInvariant();
        if (!gruposPermitidos.Contains(grupo) || !Grupos.ContainsKey(grupo))
            return (null, "Elige qué vas a subir");

        if (grupo == Enlace)
        {
            var (url, errorUrl) = ValidarEnlace(enlace);
            if (errorUrl != null) return (null, errorUrl);
            var host = new Uri(url!).Host;
            return (new Subida(Enlace, null, url, "Enlace · " + host), null);
        }

        var extensiones = Grupos[grupo];
        var (tipo, error) = Validar(archivo, extensiones);
        if (error != null)
            return (null, archivo == null || archivo.Length == 0
                ? error
                : error.StartsWith("Solo") ? $"Elegiste {NombreGrupo[grupo]}: el archivo debe ser {string.Join(" o ", extensiones)}" : error);
        return (new Subida(tipo!, archivo, null, Path.GetFileName(archivo!.FileName)), null);
    }

    // Solo direcciones http(s) completas, de hasta 500 caracteres
    public static (string? Url, string? Error) ValidarEnlace(string? enlace)
    {
        enlace = (enlace ?? "").Trim();
        if (enlace.Length == 0) return (null, "Pega el enlace");
        if (enlace.Length > 500) return (null, "El enlace es demasiado largo (máximo 500 caracteres)");
        if (!Uri.TryCreate(enlace, UriKind.Absolute, out var uri) || (uri.Scheme != Uri.UriSchemeHttps && uri.Scheme != Uri.UriSchemeHttp)
            || enlace.Any(char.IsWhiteSpace))
            return (null, "El enlace debe empezar con https:// (por ejemplo https://view.genial.ly/...)");
        return (uri.AbsoluteUri, null);
    }

    public static void Borrar(IWebHostEnvironment env, string ruta)
    {
        try { File.Delete(Path.Combine(env.WebRootPath, ruta)); } catch { }
    }

    public static string TipoContenido(string tipo) => tipo switch
    {
        "PDF" => "application/pdf",
        "DOCX" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "DOC" => "application/msword",
        "XLSX" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "PPTX" => "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        "PPT" => "application/vnd.ms-powerpoint",
        _ => "application/octet-stream"
    };
}
