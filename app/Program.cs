using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllersWithViews(o => o.Filters.Add<RepositorioTutorias.Services.AntiforgeryAmableFiltro>());
builder.Services.AddSingleton<RepositorioTutorias.Data.Db>();
builder.Services.AddSingleton<RepositorioTutorias.Services.EmailService>();
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(o =>
    {
        o.LoginPath = "/Cuenta/Login";
        o.AccessDeniedPath = "/Cuenta/Denegado";
        o.ExpireTimeSpan = TimeSpan.FromHours(8);
        o.SlidingExpiration = true;
    });

// Login con Google (cuentas institucionales). Solo se activa si en Render existen
// las variables Google__ClientId y Google__ClientSecret.
var google = builder.Configuration.GetSection("Google");
if (!string.IsNullOrWhiteSpace(google["ClientId"]) && !string.IsNullOrWhiteSpace(google["ClientSecret"]))
{
    var dominio = google["Dominio"] ?? "uteq.edu.ec";
    builder.Services.AddAuthentication()
        .AddCookie(RepositorioTutorias.Controllers.CuentaController.EsquemaExterno, o =>
        {
            o.Cookie.Name = ".RepositorioTutorias.Google";
            o.ExpireTimeSpan = TimeSpan.FromMinutes(5);
        })
        .AddGoogle(o =>
        {
            o.ClientId = google["ClientId"]!;
            o.ClientSecret = google["ClientSecret"]!;
            o.SignInScheme = RepositorioTutorias.Controllers.CuentaController.EsquemaExterno;
            o.CallbackPath = "/signin-google";
            o.Events.OnRedirectToAuthorizationEndpoint = ctx =>
            {
                // hd= hace que Google muestre solo cuentas del dominio institucional.
                ctx.Response.Redirect(ctx.RedirectUri + "&hd=" + Uri.EscapeDataString(dominio) + "&prompt=select_account");
                return Task.CompletedTask;
            };
            o.Events.OnRemoteFailure = ctx =>
            {
                ctx.Response.Redirect("/Cuenta/Login?google=cancelado");
                ctx.HandleResponse();
                return Task.CompletedTask;
            };
        });
}

builder.Services.AddAuthorization(o =>
{
    o.FallbackPolicy = new AuthorizationPolicyBuilder()
        .RequireAuthenticatedUser()
        .Build();
});
builder.Services.Configure<ForwardedHeadersOptions>(o => { o.ForwardedHeaders = Microsoft.AspNetCore.HttpOverrides.ForwardedHeaders.XForwardedFor | Microsoft.AspNetCore.HttpOverrides.ForwardedHeaders.XForwardedProto; o.KnownIPNetworks.Clear(); o.KnownProxies.Clear(); });
var app = builder.Build();
app.UseForwardedHeaders();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
    app.UseHsts();
}

app.UseHttpsRedirection();
app.UseRouting();

app.UseAuthentication();
app.UseAuthorization();

app.MapStaticAssets().AllowAnonymous();

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Cuenta}/{action=Login}/{id?}")
    .WithStaticAssets();

app.Run();
