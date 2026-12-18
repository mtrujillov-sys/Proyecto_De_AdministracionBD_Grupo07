using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Npgsql;
using RepositorioTutorias.Data;
using RepositorioTutorias.Services;

namespace RepositorioTutorias.Controllers;

[AllowAnonymous]
public class CuentaController : Controller
{
    public const string EsquemaExterno = "GoogleExterno";

    private readonly Db _db;
    private readonly EmailService _email;
    private readonly IWebHostEnvironment _env;
    private readonly ILogger<CuentaController> _log;
    private readonly IConfiguration _config;

    public CuentaController(Db db, EmailService email, IWebHostEnvironment env, ILogger<CuentaController> log, IConfiguration config)
    {
        _config = config;
        _db = db;
        _email = email;
        _env = env;
        _log = log;
    }

    private static string Hash(string token) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    private bool GoogleActivo =>
        !string.IsNullOrWhiteSpace(_config["Google:ClientId"]) && !string.IsNullOrWhiteSpace(_config["Google:ClientSecret"]);

    private string Dominio => _config["Google:Dominio"] ?? "uteq.edu.ec";

    public override void OnActionExecuted(Microsoft.AspNetCore.Mvc.Filters.ActionExecutedContext context)
    {
        ViewBag.GoogleActivo = GoogleActivo;
        ViewBag.Dominio = Dominio;
        base.OnActionExecuted(context);
    }

    [HttpGet]
    public async Task<IActionResult> Login(string? returnUrl = null, string? google = null)
    {
        if (User.Identity?.IsAuthenticated == true)
            await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);

        if (google == "cancelado")
            ViewBag.ErrorGoogle = "No se completó el inicio de sesión con Google. Inténtalo de nuevo.";

        ViewBag.ReturnUrl = returnUrl;
        return View();
    }

    // Envía al usuario a la pantalla de Google.
    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult Google(string? returnUrl = null)
    {
        if (!GoogleActivo) return RedirectToAction("Login");
        var props = new AuthenticationProperties
        {
            RedirectUri = Url.Action("GoogleRespuesta", new { returnUrl })
        };
        return Challenge(props, "Google");
    }

    // Google vuelve aquí: se valida el dominio y que el correo exista en la tabla usuario.
    [HttpGet]
    public async Task<IActionResult> GoogleRespuesta(string? returnUrl = null)
    {
        if (!GoogleActivo) return RedirectToAction("Login");

        var resultado = await HttpContext.AuthenticateAsync(EsquemaExterno);
        await HttpContext.SignOutAsync(EsquemaExterno);
        if (!resultado.Succeeded || resultado.Principal == null)
            return RedirectToAction("Login", new { google = "cancelado" });

        var correo = (resultado.Principal.FindFirstValue(ClaimTypes.Email) ?? "").Trim().ToLowerInvariant();
        if (!correo.EndsWith("@" + Dominio.ToLowerInvariant()))
        {
            ViewBag.ErrorGoogle = $"Solo se puede ingresar con un correo @{Dominio}.";
            return View("Login");
        }

        var encontrados = await _db.ConsultarAsync(
            @"SELECT u.id_usuario, u.nombres, u.id_rol, r.nombre, u.correo
              FROM usuario u
              JOIN rol r ON r.id_rol = u.id_rol
              WHERE lower(u.correo) = @correo",
            r => new { Id = r.GetInt32(0), Nombres = r.GetString(1), IdRol = r.GetInt32(2), Rol = r.GetString(3), Correo = r.GetString(4) },
            new NpgsqlParameter("correo", correo));

        if (encontrados.Count == 0)
        {
            ViewBag.ErrorGoogle = $"El correo {correo} no está registrado en el repositorio. Pide al administrador que cree tu usuario.";
            return View("Login");
        }

        var u = encontrados[0];
        await IniciarSesionAsync(u.Id, u.Nombres, u.Correo, u.IdRol, u.Rol, recordar: false);

        if (!string.IsNullOrEmpty(returnUrl) && Url.IsLocalUrl(returnUrl))
            return Redirect(returnUrl);
        return RedirectToAction("Index", "Home");
    }

    private Task IniciarSesionAsync(int id, string nombres, string correo, int idRol, string rol, bool recordar)
    {
        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, id.ToString()),
            new(ClaimTypes.Name, nombres),
            new(ClaimTypes.Email, correo),
            new("id_rol", idRol.ToString()),
            new(ClaimTypes.Role, rol)
        };
        var identidad = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        return HttpContext.SignInAsync(
            CookieAuthenticationDefaults.AuthenticationScheme,
            new ClaimsPrincipal(identidad),
            new AuthenticationProperties { IsPersistent = recordar });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Login(string correo, string contrasena, bool recordar = false, string? returnUrl = null)
    {
        correo = (correo ?? "").Trim();
        contrasena ??= "";

        if (correo.Length == 0 || contrasena.Length == 0)
        {
            ViewBag.Error = "Ingresa tu correo y tu contraseña.";
            ViewBag.Correo = correo;
            return View();
        }

      
        var encontrados = await _db.ConsultarAsync(
            @"SELECT u.id_usuario, u.nombres, u.id_rol, r.nombre
              FROM usuario u
              JOIN rol r ON r.id_rol = u.id_rol
              WHERE u.correo = @correo
                AND u.contrasena_hash = crypt(@contrasena, u.contrasena_hash)",
            r => new { Id = r.GetInt32(0), Nombres = r.GetString(1), IdRol = r.GetInt32(2), Rol = r.GetString(3) },
            new NpgsqlParameter("correo", correo),
            new NpgsqlParameter("contrasena", contrasena));

        if (encontrados.Count == 0)
        {
            ViewBag.Error = "Correo o contraseña incorrectos.";
            ViewBag.Correo = correo;
            return View();
        }

        var u = encontrados[0];
        await IniciarSesionAsync(u.Id, u.Nombres, correo, u.IdRol, u.Rol, recordar);

        if (!string.IsNullOrEmpty(returnUrl) && Url.IsLocalUrl(returnUrl))
            return Redirect(returnUrl);

        return RedirectToAction("Index", "Home");
    }

    [HttpGet]
    public IActionResult Recuperar() => View();

    [HttpGet]
    public IActionResult Denegado() => View();

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Recuperar(string correo)
    {
        correo = (correo ?? "").Trim();

        if (correo.Length == 0 || !correo.Contains('@'))
        {
            ViewBag.Error = "Ingresa un correo válido.";
            ViewBag.Correo = correo;
            return View();
        }

        var usuarios = await _db.ConsultarAsync(
            "SELECT id_usuario, nombres FROM usuario WHERE correo = @correo",
            r => new { Id = r.GetInt32(0), Nombres = r.GetString(1) },
            new NpgsqlParameter("correo", correo));

        if (usuarios.Count > 0)
        {
            var u = usuarios[0];
            var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));

            await _db.EjecutarAsync(
                @"INSERT INTO recuperacion_contrasena (id_usuario, token_hash, expira)
                  VALUES (@id, @hash, now() + interval '30 minutes')",
                new NpgsqlParameter("id", u.Id),
                new NpgsqlParameter("hash", Hash(token)));

            var enlace = Url.Action("Restablecer", "Cuenta", new { token }, Request.Scheme);

            var cuerpo = $@"<p>Hola {System.Net.WebUtility.HtmlEncode(u.Nombres)},</p>
<p>Recibimos una solicitud para restablecer tu contraseña del Repositorio de Tutorías.</p>
<p><a href=""{enlace}"">Restablecer mi contraseña</a></p>
<p>El enlace vence en 30 minutos y solo se puede usar una vez. Si no lo pediste, ignora este correo.</p>";

            var enviado = await _email.EnviarAsync(correo, "Restablecer contraseña - Repositorio de Tutorías", cuerpo);

            // Solo en desarrollo: deja el enlace en la consola por si el correo falla durante la demo.
            if (_env.IsDevelopment())
                _log.LogInformation("Enlace de recuperacion (correo enviado: {Enviado}): {Enlace}", enviado, enlace);
        }

        // Misma respuesta exista o no el correo, para no revelar que cuentas estan registradas.
        ViewBag.Enviado = true;
        return View();
    }

    private async Task<int?> BuscarUsuarioPorTokenAsync(string token)
    {
        var ids = await _db.ConsultarAsync(
            @"SELECT id_usuario FROM recuperacion_contrasena
              WHERE token_hash = @hash AND NOT usado AND expira > now()",
            r => r.GetInt32(0),
            new NpgsqlParameter("hash", Hash(token ?? "")));
        return ids.Count > 0 ? ids[0] : null;
    }

    [HttpGet]
    public async Task<IActionResult> Restablecer(string token)
    {
        if (string.IsNullOrEmpty(token) || await BuscarUsuarioPorTokenAsync(token) == null)
        {
            ViewBag.Invalido = true;
            return View();
        }
        ViewBag.Token = token;
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Restablecer(string token, string nueva, string confirmar)
    {
        var idUsuario = string.IsNullOrEmpty(token) ? null : await BuscarUsuarioPorTokenAsync(token);
        if (idUsuario == null)
        {
            ViewBag.Invalido = true;
            return View();
        }

        ViewBag.Token = token;
        nueva ??= "";

        if (nueva.Length < 8)
        {
            ViewBag.Error = "La contraseña debe tener al menos 8 caracteres.";
            return View();
        }
        if (nueva != confirmar)
        {
            ViewBag.Error = "Las contraseñas no coinciden.";
            return View();
        }

        await _db.EjecutarAsync(
            "UPDATE usuario SET contrasena_hash = crypt(@nueva, gen_salt('bf')) WHERE id_usuario = @id",
            new NpgsqlParameter("nueva", nueva),
            new NpgsqlParameter("id", idUsuario.Value));

        await _db.EjecutarAsync(
            "UPDATE recuperacion_contrasena SET usado = true WHERE token_hash = @hash",
            new NpgsqlParameter("hash", Hash(token)));

        ViewBag.Token = null;
        ViewBag.Hecho = true;
        return View();
    }

    public async Task<IActionResult> Salir()
    {
        await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
        return RedirectToAction("Login");
    }
}