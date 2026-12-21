using System.Security.Claims;

namespace RepositorioTutorias.Models;

// Modelos de las pantallas del prototipo: carpetas, formatos, asignaciones y seguimiento.

public class PeriodoOpcion
{
    public int Id { get; set; }
    public string Nombre { get; set; } = "";
    public string Estado { get; set; } = "";
    public bool Activo => Estado == "ACTIVO";
}

public class AsignacionTutoria
{
    public int Id { get; set; }
    public int IdUsuario { get; set; }
    public string Tutor { get; set; } = "";
    public int IdPeriodo { get; set; }
    public string Periodo { get; set; } = "";
    public int IdCarrera { get; set; }
    public string Carrera { get; set; } = "";
    public int Semestre { get; set; }
    public string Paralelo { get; set; } = "";

    public string Curso => $"{Textos.Ordinal(Semestre)} semestre · Paralelo {Paralelo}";
    public string Corto => $"{Carrera} · {Textos.Ordinal(Semestre)} semestre · {Paralelo}";
}

public class Carpeta
{
    public int Id { get; set; }            // periodo_categoria.id
    public int IdCategoria { get; set; }
    public string Nombre { get; set; } = "";
    public bool Activa { get; set; }
    public int? IdDocumento { get; set; }  // documento entregado (si hay)
    public bool Entregada => IdDocumento != null;
    public string? TipoDocumento { get; set; } // PDF, DOCX, PPTX, ENLACE...
    public bool EsEnlace => TipoDocumento == "ENLACE";
    public int Asignados { get; set; }     // solo en la vista del administrador
    public int Entregados { get; set; }
}

// Quién subió en una carpeta (administrador)
public class EntregaCurso
{
    public AsignacionTutoria Asignacion { get; set; } = new();
    public int? IdDocumento { get; set; }
    public DateTime? Fecha { get; set; }
}

public class EntregasCarpetaVista
{
    public Carpeta Carpeta { get; set; } = new();
    public int IdPeriodo { get; set; }
    public string Periodo { get; set; } = "";
    public List<EntregaCurso> Cursos { get; set; } = new();
}

public class Formato
{
    public int Id { get; set; }
    public string Nombre { get; set; } = "";
    public string NombreArchivo { get; set; } = "";
    public string TipoArchivo { get; set; } = "";
    public string? Url { get; set; }
    public bool EsEnlace => TipoArchivo == "ENLACE";
}

// Mis carpetas (tutor)
public class MisCarpetasVista
{
    public List<PeriodoOpcion> Periodos { get; set; } = new();
    public int? IdPeriodo { get; set; }
    public List<AsignacionTutoria> Asignaciones { get; set; } = new();
    public AsignacionTutoria? Asignacion { get; set; }
    public List<Carpeta> Carpetas { get; set; } = new();
    public int Formatos { get; set; }
    public bool PeriodoActivo => Periodos.FirstOrDefault(p => p.Id == IdPeriodo)?.Activo == true;
}

// Carpetas por periodo (administrador)
public class CarpetasPeriodoVista
{
    public List<PeriodoOpcion> Periodos { get; set; } = new();
    public int? IdPeriodo { get; set; }
    public List<Carpeta> Carpetas { get; set; } = new();
}

// Subir documento y documento entregado
public class SubirDocumentoVista
{
    public AsignacionTutoria Asignacion { get; set; } = new();
    public Carpeta Carpeta { get; set; } = new();
    public string? Error { get; set; }
    public TipoSubidaVista Tipo { get; set; } = new() { Grande = true };
    public bool PeriodoActivo { get; set; } = true;
}

// Asignaciones (administrador)
public class TutorAsignaciones
{
    public int IdUsuario { get; set; }
    public string Tutor { get; set; } = "";
    public List<AsignacionTutoria> Cursos { get; set; } = new();
}

public class AsignacionesVista
{
    public List<PeriodoOpcion> Periodos { get; set; } = new();
    public int? IdPeriodo { get; set; }
    public List<TutorAsignaciones> Tutores { get; set; } = new();

    // Búsqueda y filtro por carrera (pensado para miles de tutores)
    public string? Buscar { get; set; }
    public int? Carrera { get; set; }
    public List<CarreraOpcion> Carreras { get; set; } = new();
    public int TotalTutores { get; set; }
    public const int Maximo = 60;
}

public class CarreraOpcion
{
    public int Id { get; set; }
    public string Nombre { get; set; } = "";
}

// Resultado del buscador de tutores (pantalla "Asignar tutor")
public class TutorEncontrado
{
    public int Id { get; set; }
    public string Nombre { get; set; } = "";
    public string Correo { get; set; } = "";
    public string Carrera { get; set; } = "";
}

public class AsignacionForm
{
    public int IdUsuario { get; set; }
    public int IdPeriodo { get; set; }
    public int IdCarrera { get; set; }
    public int Semestre { get; set; } = 1;
    public string Paralelo { get; set; } = "A";
}

// Seguimiento paso a paso
public class PasoSeguimiento
{
    public string Texto { get; set; } = "";
    public string Estado { get; set; } = "pendiente";   // hecho | actual | pendiente | fijo
    public string? Url { get; set; }
}

public class OpcionSeguimiento
{
    public string Titulo { get; set; } = "";
    public string Detalle { get; set; } = "";
    public string Icono { get; set; } = "users";
    public string? Url { get; set; }                    // null = deshabilitada
}

public class SeguimientoVista
{
    public string Titulo { get; set; } = "Seguimiento";
    public string Subtitulo { get; set; } = "";
    public List<PasoSeguimiento> Pasos { get; set; } = new();
    public string? CarreraFija { get; set; }
    public List<OpcionSeguimiento> Opciones { get; set; } = new();
    public AsignacionTutoria? Asignacion { get; set; }
    public List<Carpeta> Carpetas { get; set; } = new();
}

public static class Textos
{
    public static string Ordinal(int n) => n switch
    {
        1 => "1ro", 2 => "2do", 3 => "3ro", 4 => "4to", 5 => "5to",
        6 => "6to", 7 => "7mo", 8 => "8vo", 9 => "9no", 10 => "10mo", _ => n + "°"
    };
}

// Atajos para leer la sesión
public static class Sesion
{
    public const string Admin = "administrador general";
    public const string Tutor = "tutor";
    public const string Coordinadores = "coordinador de carrera,coordinador de area";

    public static int Id(this ClaimsPrincipal u) =>
        int.TryParse(u.FindFirst(ClaimTypes.NameIdentifier)?.Value, out var id) ? id : 0;

    public static string Rol(this ClaimsPrincipal u) => u.FindFirst(ClaimTypes.Role)?.Value ?? "";
    public static bool EsAdmin(this ClaimsPrincipal u) => u.Rol() == Admin;
    public static bool EsTutor(this ClaimsPrincipal u) => u.Rol() == Tutor;
    public static bool EsCoordinador(this ClaimsPrincipal u) => u.Rol().StartsWith("coordinador");
}

// Selector "¿Qué vas a subir?" (Word, PDF, PowerPoint, Enlace...) con su zona de archivo o campo de enlace
public class TipoSubidaVista
{
    public string[] Grupos { get; set; } = { "WORD", "PDF", "POWERPOINT", "ENLACE" };
    public string Elegido { get; set; } = "WORD";
    public string? Enlace { get; set; }
    public bool Grande { get; set; }
    public bool Requerido { get; set; } = true;
}

// Selector de periodo (con el indicador del periodo activo)
public class SelectorPeriodoVista
{
    public List<PeriodoOpcion> Periodos { get; set; } = new();
    public int? IdPeriodo { get; set; }
    // Otros filtros de la página que se conservan al cambiar de periodo
    public Dictionary<string, string?> Extras { get; set; } = new();
}
