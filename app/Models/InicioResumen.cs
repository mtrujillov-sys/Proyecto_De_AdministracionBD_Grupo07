namespace RepositorioTutorias.Models;

public class InicioResumen
{
    public string? PeriodoActivo { get; set; }
    public long Categorias { get; set; }
    public long Carreras { get; set; }
    public long Documentos { get; set; }
    public long Usuarios { get; set; }
    public List<DocumentoReciente> Recientes { get; set; } = new();
}

public class DocumentoReciente
{
    public string Titulo { get; set; } = "";
    public string Periodo { get; set; } = "";
    public string Categoria { get; set; } = "";
}
