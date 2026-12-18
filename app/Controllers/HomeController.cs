using System.Diagnostics;
using Microsoft.AspNetCore.Mvc;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;

namespace RepositorioTutorias.Controllers;

public class HomeController : Controller
{
    private readonly Db _db;

    public HomeController(Db db) => _db = db;

    // Cada rol entra directo a su pantalla del prototipo
    public IActionResult Index()
    {
        if (User.EsCoordinador()) return RedirectToAction("Index", "Seguimiento");
        return RedirectToAction("Index", "Carpetas");
    }

    // Panel con el resumen general (menú Administración)
    [Microsoft.AspNetCore.Authorization.Authorize(Roles = Sesion.Admin)]
    public async Task<IActionResult> Panel()
    {
        var filas = await _db.ConsultarAsync(
            @"SELECT
                (SELECT nombre FROM periodo WHERE id_periodo = fn_periodo_activo()),
                (SELECT COUNT(*) FROM categoria_documental),
                (SELECT COUNT(*) FROM carrera),
                (SELECT COUNT(*) FROM documento),
                (SELECT COUNT(*) FROM usuario)",
            r => new InicioResumen
            {
                PeriodoActivo = r.IsDBNull(0) ? null : r.GetString(0),
                Categorias = r.GetInt64(1),
                Carreras = r.GetInt64(2),
                Documentos = r.GetInt64(3),
                Usuarios = r.GetInt64(4)
            });

        filas[0].Recientes = await _db.ConsultarAsync(
            @"SELECT d.titulo, p.nombre, c.nombre
              FROM documento d
              JOIN periodo p ON p.id_periodo = d.id_periodo
              JOIN categoria_documental c ON c.id_categoria = d.id_categoria
              ORDER BY d.fecha_subida DESC LIMIT 3",
            r => new DocumentoReciente { Titulo = r.GetString(0), Periodo = r.GetString(1), Categoria = r.GetString(2) });

        return View(filas[0]);
    }

    public IActionResult Privacy()
    {
        return View();
    }

    [ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
    public IActionResult Error()
    {
        return View(new ErrorViewModel { RequestId = Activity.Current?.Id ?? HttpContext.TraceIdentifier });
    }
}