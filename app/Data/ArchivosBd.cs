using Npgsql;

namespace RepositorioTutorias.Data;

// Lee el contenido de un archivo: primero desde la base (rf05_archivos_en_bd.sql);
// si no está ahí, desde wwwroot (archivos subidos antes de este cambio).
public static class ArchivosBd
{
    public static async Task<byte[]?> Documento(Db db, IWebHostEnvironment env, int id, string ruta)
    {
        var enBase = await db.ConsultarAsync(
            "SELECT contenido FROM documento_contenido WHERE id_documento = @id",
            r => (byte[])r.GetValue(0), new NpgsqlParameter("id", id));
        return enBase.Count > 0 ? enBase[0] : await DelDisco(env, ruta);
    }

    public static async Task<byte[]?> Formato(Db db, IWebHostEnvironment env, int id, string ruta)
    {
        var enBase = await db.ConsultarAsync(
            "SELECT contenido FROM formato WHERE id = @id AND contenido IS NOT NULL",
            r => (byte[])r.GetValue(0), new NpgsqlParameter("id", id));
        return enBase.Count > 0 ? enBase[0] : await DelDisco(env, ruta);
    }

    private static async Task<byte[]?> DelDisco(IWebHostEnvironment env, string ruta)
    {
        var archivo = Path.Combine(env.WebRootPath, ruta);
        return File.Exists(archivo) ? await File.ReadAllBytesAsync(archivo) : null;
    }
}
