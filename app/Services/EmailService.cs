using System.Net;
using System.Net.Mail;

namespace RepositorioTutorias.Services;

public class EmailService
{
    private readonly IConfiguration _config;
    private readonly ILogger<EmailService> _log;

    public EmailService(IConfiguration config, ILogger<EmailService> log)
    {
        _config = config;
        _log = log;
    }

    // Devuelve false si no se pudo enviar. Nunca lanza excepciones para no tumbar la app.
    public async Task<bool> EnviarAsync(string para, string asunto, string cuerpoHtml)
    {
        try
        {
            var host = _config["Smtp:Host"];
            var usuario = _config["Smtp:Usuario"];
            var clave = _config["Smtp:Clave"];
            if (string.IsNullOrEmpty(host) || string.IsNullOrEmpty(usuario) || string.IsNullOrEmpty(clave))
            {
                _log.LogWarning("Falta la configuracion Smtp en user-secrets.");
                return false;
            }

            var puerto = int.Parse(_config["Smtp:Puerto"] ?? "587");
            using var smtp = new SmtpClient(host, puerto)
            {
                EnableSsl = true,
                Credentials = new NetworkCredential(usuario, clave)
            };
            using var msg = new MailMessage
            {
                From = new MailAddress(usuario, "Repositorio de Tutorías"),
                Subject = asunto,
                Body = cuerpoHtml,
                IsBodyHtml = true
            };
            msg.To.Add(para);
            await smtp.SendMailAsync(msg);
            return true;
        }
        catch (Exception ex)
        {
            _log.LogError(ex, "No se pudo enviar el correo a {Para}", para);
            return false;
        }
    }
}