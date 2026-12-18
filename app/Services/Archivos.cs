namespace RepositorioTutorias.Services;

// Guarda los archivos subidos en wwwroot/uploads (igual que DocumentosController).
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
        _ => "application/octet-stream"
    };
}
