/* 00_base.sql
 * Base compartida del Repositorio de Tutorias.
 * La base de datos "repositorioTutorias" se crea antes (ver README).
 */

CREATE TABLE IF NOT EXISTS rol (
    id_rol  INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre  VARCHAR(50) NOT NULL UNIQUE
);

INSERT INTO rol (nombre) VALUES
    ('administrador general'),
    ('coordinador de carrera'),
    ('coordinador de area'),
    ('tutor')
ON CONFLICT (nombre) DO NOTHING;
