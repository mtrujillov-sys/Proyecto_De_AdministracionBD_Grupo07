using System.Net.Http.Headers;

namespace RepositorioTutorias.Services;

// Guarda en Supabase Storage si hay Supabase:Url y Supabase:Key.
// Si no estan configurados, guarda en el servidor (wwwroot/uploads).
public class AlmacenArchivos
{
    private readonly IConfiguration _config;
    private readonly IWebHostEnvironment _env;
    private readonly IHttpClientFactory _http;

    public AlmacenArchivos(IConfiguration config, IWebHostEnvironment env, IHttpClientFactory http)
    {
        _config = config;
        _env = env;
        _http = http;
    }

    private bool UsaSupabase =>
        !string.IsNullOrWhiteSpace(_config["Supabase:Url"]) &&
        !string.IsNullOrWhiteSpace(_config["Supabase:Key"]);

    private HttpRequestMessage Peticion(HttpMethod metodo, string ruta)
    {
        var bucket = _config["Supabase:Bucket"] ?? "repositorio";
        var url = $"{_config["Supabase:Url"]!.TrimEnd('/')}/storage/v1/object/{bucket}/{ruta}";
        var p = new HttpRequestMessage(metodo, url);
        p.Headers.Add("apikey", _config["Supabase:Key"]);
        p.Headers.Authorization = new AuthenticationHeaderValue("Bearer", _config["Supabase:Key"]);
        return p;
    }

    // Devuelve la ruta que se guarda en la base de datos
    public async Task<string> GuardarAsync(IFormFile archivo)
    {
        var nombre = Guid.NewGuid() + Path.GetExtension(archivo.FileName).ToLowerInvariant();

        if (!UsaSupabase)
        {
            var carpeta = Path.Combine(_env.WebRootPath, "uploads");
            Directory.CreateDirectory(carpeta);
            await using var destino = File.Create(Path.Combine(carpeta, nombre));
            await archivo.CopyToAsync(destino);
            return "uploads/" + nombre;
        }

        var ruta = "documentos/" + nombre;
        using var peticion = Peticion(HttpMethod.Post, ruta);
        peticion.Content = new StreamContent(archivo.OpenReadStream());
        peticion.Content.Headers.ContentType = new MediaTypeHeaderValue(
            nombre.EndsWith(".pdf")
                ? "application/pdf"
                : "application/vnd.openxmlformats-officedocument.wordprocessingml.document");
        using var respuesta = await _http.CreateClient().SendAsync(peticion);
        respuesta.EnsureSuccessStatusCode();
        return ruta;
    }

    public async Task<byte[]?> LeerAsync(string ruta)
    {
        if (ruta.StartsWith("uploads/"))
        {
            var local = Path.Combine(_env.WebRootPath, ruta);
            return File.Exists(local) ? await File.ReadAllBytesAsync(local) : null;
        }

        if (!UsaSupabase) return null;
        using var peticion = Peticion(HttpMethod.Get, ruta);
        using var respuesta = await _http.CreateClient().SendAsync(peticion);
        return respuesta.IsSuccessStatusCode ? await respuesta.Content.ReadAsByteArrayAsync() : null;
    }

    // Borra el archivo (se usa si despues falla el registro en la base de datos)
    public async Task EliminarAsync(string ruta)
    {
        try
        {
            if (ruta.StartsWith("uploads/"))
            {
                var local = Path.Combine(_env.WebRootPath, ruta);
                if (File.Exists(local)) File.Delete(local);
                return;
            }

            if (!UsaSupabase) return;
            using var peticion = Peticion(HttpMethod.Delete, ruta);
            using var respuesta = await _http.CreateClient().SendAsync(peticion);
        }
        catch (Exception)
        {
            // Limpieza de mejor esfuerzo: si falla, el archivo huerfano no afecta a la aplicacion
        }
    }
}
