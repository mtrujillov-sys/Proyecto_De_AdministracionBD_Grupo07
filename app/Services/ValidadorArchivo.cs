namespace RepositorioTutorias.Services;

// Comprueba el archivo por su extension Y por su contenido (primeros bytes),
// para que no se pueda subir otro tipo de archivo renombrado a .pdf o .docx.
public static class ValidadorArchivo
{
    public const int TamanoMaximo = 10 * 1024 * 1024; // 10 MB

    private static readonly byte[] FirmaPdf = "%PDF"u8.ToArray();
    private static readonly byte[] FirmaZip = { 0x50, 0x4B, 0x03, 0x04 }; // un .docx es un ZIP

    // Devuelve "PDF" o "DOCX" si el archivo es valido; si no, null.
    public static async Task<string?> TipoValidoAsync(IFormFile? archivo)
    {
        if (archivo == null || archivo.Length == 0 || archivo.Length > TamanoMaximo) return null;

        var ext = Path.GetExtension(archivo.FileName).ToLowerInvariant();
        if (ext != ".pdf" && ext != ".docx") return null;

        var cabecera = new byte[4];
        await using (var s = archivo.OpenReadStream())
        {
            var leidos = await s.ReadAtLeastAsync(cabecera, 4, throwOnEndOfStream: false);
            if (leidos < 4) return null;
        }

        if (ext == ".pdf") return cabecera.SequenceEqual(FirmaPdf) ? "PDF" : null;
        return cabecera.SequenceEqual(FirmaZip) ? "DOCX" : null;
    }
}
