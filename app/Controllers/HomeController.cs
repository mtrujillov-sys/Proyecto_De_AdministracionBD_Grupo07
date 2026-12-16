using System.Diagnostics;
using Microsoft.AspNetCore.Mvc;
using RepositorioTutorias.Data;
using RepositorioTutorias.Models;

namespace RepositorioTutorias.Controllers;

public class HomeController : Controller
{
    private readonly Db _db;

    public HomeController(Db db) => _db = db;

    public async Task<IActionResult> Index()
    {
        var filas = await _db.ConsultarAsync(
            @"SELECT
                (SELECT nombre FROM periodo WHERE id_periodo = fn_periodo_activo()),
                (SELECT COUNT(*) FROM categoria_documental),
                (SELECT COUNT(*) FROM carrera),
                (SELECT COUNT(*) FROM documento)",
            r => new InicioResumen
            {
                PeriodoActivo = r.IsDBNull(0) ? null : r.GetString(0),
                Categorias = r.GetInt64(1),
                Carreras = r.GetInt64(2),
                Documentos = r.GetInt64(3)
            });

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