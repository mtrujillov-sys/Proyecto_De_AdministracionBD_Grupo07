using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Npgsql;
using RepositorioTutorias.Data;

namespace RepositorioTutorias.Controllers;

[AllowAnonymous]
public class CuentaController : Controller
{
    private readonly Db _db;

    public CuentaController(Db db) => _db = db;

    [HttpGet]
    public async Task<IActionResult> Login(string? returnUrl = null)
    {
        if (User.Identity?.IsAuthenticated == true)
            await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);

        ViewBag.ReturnUrl = returnUrl;
        return View();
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
            @"SELECT id_usuario, nombres, id_rol
              FROM usuario
              WHERE correo = @correo
                AND contrasena_hash = crypt(@contrasena, contrasena_hash)",
            r => new { Id = r.GetInt32(0), Nombres = r.GetString(1), IdRol = r.GetInt32(2) },
            new NpgsqlParameter("correo", correo),
            new NpgsqlParameter("contrasena", contrasena));

        if (encontrados.Count == 0)
        {
            ViewBag.Error = "Correo o contraseña incorrectos.";
            ViewBag.Correo = correo;
            return View();
        }

        var u = encontrados[0];
        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, u.Id.ToString()),
            new(ClaimTypes.Name, u.Nombres),
            new("id_rol", u.IdRol.ToString())
        };
        var identidad = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        await HttpContext.SignInAsync(
            CookieAuthenticationDefaults.AuthenticationScheme,
            new ClaimsPrincipal(identidad),
            new AuthenticationProperties { IsPersistent = recordar });

        if (!string.IsNullOrEmpty(returnUrl) && Url.IsLocalUrl(returnUrl))
            return Redirect(returnUrl);

        return RedirectToAction("Index", "Home");
    }

    public async Task<IActionResult> Salir()
    {
        await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
        return RedirectToAction("Login");
    }
}