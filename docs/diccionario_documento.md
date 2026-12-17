# Diccionario de datos: tabla documento

Proyecto Repositorio de Tutorías, Administración de Bases de Datos (UTEQ), Grupo 07.
Autora: Mayummy.

## 1. Descripción
La tabla `documento` guarda los archivos (PDF o DOCX) que los tutores suben a cada periodo académico, con su categoría y su carrera.

## 2. Columnas

| Columna | Tipo | Nulo | Clave / Valor por defecto | Descripción |
|---|---|---|---|---|
| id_documento | integer (serial) | No | PK, secuencia | Identificador único del documento |
| titulo | varchar(200) | No | CHECK: no vacío | Título que el tutor da al documento |
| nombre_archivo | varchar(255) | No | | Nombre original del archivo subido |
| ruta_archivo | varchar(500) | No | | Ubicación del archivo en el servidor |
| tipo_archivo | varchar(10) | No | CHECK: PDF o DOCX | Formato del archivo |
| tamano_bytes | integer | No | CHECK: mayor que 0 y máximo 10485760 | Tamaño del archivo (máximo 10 MB) |
| fecha_subida | timestamp | No | now() | Fecha y hora de la subida |
| id_usuario | integer | No | FK a usuario (RESTRICT) | Tutor que sube el documento |
| id_periodo | integer | No | FK a periodo (RESTRICT) | Periodo académico del documento |
| id_categoria | integer | No | FK a categoria_documental (RESTRICT) | Categoría del documento |
| id_carrera | integer | No | FK a carrera (RESTRICT) | Carrera a la que corresponde |
| anulado | boolean | No | false | Marca de borrado lógico |
| motivo_anulacion | text | Sí | | Motivo por el que se anuló |
| fecha_anulacion | timestamp | Sí | | Fecha y hora de la anulación |

## 3. Índices
- documento_pkey: clave primaria.
- idx_documento_carrera: filtro por carrera.
- idx_documento_fecha: orden por fecha de subida (descendente).
- idx_documento_periodo_categoria: filtro por periodo y categoría.

## 4. Relaciones
- Un usuario (tutor) sube muchos documentos.
- Un periodo tiene muchos documentos.
- Una categoría documental agrupa muchos documentos.
- Una carrera tiene muchos documentos.

Las claves foráneas usan ON DELETE RESTRICT: no se puede borrar un usuario, periodo, categoría o carrera que tenga documentos, así no quedan documentos huérfanos.

Tablas relacionadas: `auditoria_documento` (historial de cambios, llenada por disparadores) y `resumen_periodo` (totales generados por el procedimiento sp_resumen_periodo).

## 5. Normalización
- **1FN:** cada columna guarda un solo valor, sin listas ni grupos repetidos, y existe una clave primaria (id_documento).
- **2FN:** la clave primaria es de una sola columna, por lo que no hay dependencias parciales.
- **3FN:** ningún dato depende de una columna que no sea la clave. El nombre del periodo, de la categoría y de la carrera no se repite en documento: vive en su propia tabla y se enlaza por id_periodo, id_categoria e id_carrera.

Observación: tipo_archivo se puede deducir de la extensión de nombre_archivo. Se conserva para validarlo con un CHECK y para filtrar más rápido.