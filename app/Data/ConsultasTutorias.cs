using Npgsql;
using RepositorioTutorias.Models;

namespace RepositorioTutorias.Data;

// Consultas que comparten Carpetas, Asignaciones y Seguimiento.
public static class ConsultasTutorias
{
    public const string SelectAsignacion = @"
        SELECT a.id, a.id_usuario, u.nombres, a.id_periodo, p.nombre, a.id_carrera, c.nombre, a.semestre, a.paralelo
        FROM asignacion_tutoria a
        JOIN usuario u ON u.id_usuario = a.id_usuario
        JOIN periodo p ON p.id_periodo = a.id_periodo
        JOIN carrera c ON c.id_carrera = a.id_carrera";

    public static AsignacionTutoria MapearAsignacion(NpgsqlDataReader r) => new()
    {
        Id = r.GetInt32(0), IdUsuario = r.GetInt32(1), Tutor = r.GetString(2),
        IdPeriodo = r.GetInt32(3), Periodo = r.GetString(4),
        IdCarrera = r.GetInt32(5), Carrera = r.GetString(6),
        Semestre = r.GetInt16(7), Paralelo = r.GetString(8)
    };

    public static PeriodoOpcion MapearPeriodo(NpgsqlDataReader r) =>
        new() { Id = r.GetInt32(0), Nombre = r.GetString(1), Estado = r.GetString(2) };

    // Todos los periodos, del más reciente al más antiguo
    public static Task<List<PeriodoOpcion>> Periodos(Db db) =>
        db.ConsultarAsync("SELECT id_periodo, nombre, estado FROM periodo ORDER BY fecha_inicio DESC, nombre DESC", MapearPeriodo);

    // El periodo pedido si existe; si no, el activo; si no, el más reciente
    public static int? Elegir(List<PeriodoOpcion> periodos, int? pedido) =>
        periodos.FirstOrDefault(p => p.Id == pedido)?.Id
        ?? periodos.FirstOrDefault(p => p.Activo)?.Id
        ?? periodos.FirstOrDefault()?.Id;

    public static async Task<AsignacionTutoria?> Asignacion(Db db, int id) =>
        (await db.ConsultarAsync(SelectAsignacion + " WHERE a.id = @id", MapearAsignacion,
            new NpgsqlParameter("id", id))).FirstOrDefault();

    // Carpetas activas del periodo de la asignación, con el documento entregado (si hay)
    public static Task<List<Carpeta>> CarpetasDe(Db db, AsignacionTutoria a) =>
        db.ConsultarAsync(@"
            SELECT pc.id, pc.id_categoria, c.nombre, pc.activa, d.id_documento, d.tipo_archivo
            FROM periodo_categoria pc
            JOIN categoria_documental c ON c.id_categoria = pc.id_categoria
            LEFT JOIN LATERAL (
                SELECT id_documento, tipo_archivo FROM documento
                WHERE asignacion_id = @a AND periodo_categoria_id = pc.id AND NOT anulado
                ORDER BY fecha_subida DESC LIMIT 1) d ON true
            WHERE pc.id_periodo = @p AND pc.activa
            ORDER BY pc.id",
            r =>
            {
                var c = MapearCarpeta(r);
                c.TipoDocumento = r.IsDBNull(5) ? null : r.GetString(5);
                return c;
            },
            new NpgsqlParameter("a", a.Id), new NpgsqlParameter("p", a.IdPeriodo));

    public static Carpeta MapearCarpeta(NpgsqlDataReader r) => new()
    {
        Id = r.GetInt32(0), IdCategoria = r.GetInt32(1), Nombre = r.GetString(2),
        Activa = r.GetBoolean(3), IdDocumento = r.IsDBNull(4) ? null : r.GetInt32(4)
    };
}
