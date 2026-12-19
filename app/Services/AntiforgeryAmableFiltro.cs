using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace RepositorioTutorias.Services;

// Si el token de seguridad de un formulario ya no sirve (por ejemplo porque la página estuvo abierta mientras
// la aplicación se reiniciaba), en vez de mostrar una página vacía con error 400 se vuelve a una pantalla segura.
public class AntiforgeryAmableFiltro : IAlwaysRunResultFilter
{
    public void OnResultExecuting(ResultExecutingContext contexto)
    {
        if (contexto.Result?.GetType().Name != "AntiforgeryValidationFailedResult") return;
        var autenticado = contexto.HttpContext.User.Identity?.IsAuthenticated ?? false;
        contexto.Result = new RedirectResult(autenticado ? "/Home/Index" : "/Cuenta/Login");
    }

    public void OnResultExecuted(ResultExecutedContext contexto) { }
}
