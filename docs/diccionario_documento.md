# Diccionario de datos: tablas documento, documento_contenido y formato

Proyecto Repositorio de Tutorías, Administración de Bases de Datos (UTEQ), Grupo 07.
Autora: Mayummy.

## 1. Descripción
- `documento` guarda cada entrega que un tutor sube a una carpeta de un periodo académico: un archivo de Word, PDF o PowerPoint, o un enlace (por ejemplo una presentación de Genially).
- `documento_contenido` guarda los bytes del archivo en la base, para que no se pierdan cuando la aplicación se vuelve a desplegar. Tiene una fila por cada documento que es un archivo (los enlaces no tienen contenido).
- `formato` guarda las plantillas que el administrador sube y los tutores descargan. Es una tabla independiente, sin relaciones con otras.

## 2. Tabla documento

| Columna | Tipo | Nulo | Clave / Valor por defecto | Descripción |
|---|---|---|---|---|
| id_documento | integer (serial) | No | PK, secuencia | Identificador único del documento |
| titulo | varchar(200) | No | CHECK: no vacío | Título del documento |
| nombre_archivo | varchar(255) | No | | Nombre original del archivo (o del enlace) |
| ruta_archivo | varchar(500) | No | | Marca de dónde está el contenido: `bd` (archivo guardado en la base) o `enlace` |
| tipo_archivo | varchar(10) | No | CHECK: PDF, DOCX, DOC, PPTX, PPT o ENLACE | Formato del documento |
| tamano_bytes | integer | No | CHECK: de 1 a 10485760 (10 MB); 0 si es ENLACE | Tamaño del archivo |
| fecha_subida | timestamp | No | now() | Fecha y hora de la subida |
| id_usuario | integer | No | FK a usuario (RESTRICT) | Tutor que sube el documento |
| id_periodo | integer | No | FK a periodo (RESTRICT) | Periodo académico del documento |
| id_categoria | integer | No | FK a categoria_documental (RESTRICT) | Categoría del documento |
| id_carrera | integer | No | FK a carrera (RESTRICT) | Carrera a la que corresponde |
| anulado | boolean | No | false | Marca de borrado lógico |
| motivo_anulacion | text | Sí | | Motivo por el que se anuló |
| fecha_anulacion | timestamp | Sí | | Fecha y hora de la anulación |
| asignacion_id | integer | Sí | FK a asignacion_tutoria (RESTRICT) | Curso asignado al tutor con el que se entrega |
| periodo_categoria_id | integer | Sí | FK a periodo_categoria (RESTRICT) | Carpeta (categoría habilitada en un periodo) donde se guarda |
| ruta_storage | varchar(500) | Sí | | Sin uso: la aplicación guarda el contenido en la base (documento_contenido) |
| url_enlace | varchar(500) | Sí | CHECK: obligatorio si es ENLACE y debe empezar con http:// o https://; vacío en los demás tipos | Dirección del enlace |

### Índices
- documento_pkey: clave primaria.
- idx_documento_carrera: filtro por carrera.
- idx_documento_fecha: orden por fecha de subida (descendente).
- idx_documento_periodo_categoria: filtro por periodo y categoría.
- idx_documento_asignacion_carpeta: filtro por curso asignado y carpeta.

### Disparadores
- trg_validar_documento (T08): antes de guardar, revisa el nombre, la categoría, la extensión o el enlace.
- trg_bloquear_periodo_cerrado (T09): antes de guardar, rechaza el documento si el periodo está cerrado.
- trg_auditoria_documento (T10): al cambiar o borrar, guarda cómo estaba el documento en auditoria_documento.

## 3. Tabla documento_contenido

| Columna | Tipo | Nulo | Clave / Valor por defecto | Descripción |
|---|---|---|---|---|
| id_documento | integer | No | PK y FK a documento (CASCADE) | Documento al que pertenece el contenido |
| contenido | bytea | No | CHECK: de 1 byte a 10 MB | Bytes del archivo |

Se borra junto con su documento (ON DELETE CASCADE).

## 4. Tabla formato

| Columna | Tipo | Nulo | Clave / Valor por defecto | Descripción |
|---|---|---|---|---|
| id | integer | No | PK | Identificador del formato |
| nombre | varchar(150) | No | CHECK: no vacío | Nombre que ven los tutores |
| nombre_archivo | varchar(255) | No | | Nombre original del archivo (o del enlace) |
| ruta_archivo | varchar(500) | No | | Marca de dónde está el contenido |
| tipo_archivo | varchar(10) | No | CHECK: DOCX, DOC, PDF, XLSX, PPTX, PPT o ENLACE | Formato del archivo |
| tamano_bytes | integer | No | CHECK: de 1 a 10485760 (10 MB); 0 si es ENLACE | Tamaño del archivo |
| fecha_subida | timestamp | No | now() | Fecha y hora de la subida |
| activo | boolean | No | true | Si los tutores lo ven o no |
| contenido | bytea | Sí | | Bytes del archivo (vacío si es enlace) |
| url_enlace | varchar(500) | Sí | CHECK: obligatorio si es ENLACE y debe empezar con http:// o https://; vacío en los demás tipos | Dirección del enlace |

Los formatos también pueden ser de Excel (XLSX), a diferencia de los documentos de los tutores.

## 5. Relaciones
- Un usuario (tutor) sube muchos documentos.
- Un periodo tiene muchos documentos.
- Una categoría documental agrupa muchos documentos.
- Una carrera tiene muchos documentos.
- Un curso asignado (asignacion_tutoria) entrega varios documentos, uno por carpeta.
- Una carpeta (periodo_categoria) recibe documentos de varios tutores.
- Un documento tiene como máximo una fila en documento_contenido.

Las claves foráneas de documento usan ON DELETE RESTRICT: no se puede borrar un usuario, periodo, categoría, carrera, curso asignado o carpeta que tenga documentos, así no quedan documentos huérfanos.

Tablas relacionadas: `auditoria_documento` (historial de cambios, llenada por el disparador) y `resumen_periodo` (totales generados por el procedimiento sp_resumen_periodo).

## 6. Normalización
- **1FN:** cada columna guarda un solo valor, sin listas ni grupos repetidos, y cada tabla tiene clave primaria.
- **2FN:** las claves primarias son de una sola columna, por lo que no hay dependencias parciales.
- **3FN:** ningún dato depende de una columna que no sea la clave. El nombre del periodo, de la categoría y de la carrera no se repite en documento: vive en su propia tabla y se enlaza por id_periodo, id_categoria e id_carrera. El contenido del archivo está en documento_contenido para no cargar la tabla documento con bytes.

Observaciones:
- tipo_archivo se puede deducir de la extensión de nombre_archivo. Se conserva para validarlo con un CHECK y para filtrar más rápido.
- id_periodo e id_categoria de documento se pueden deducir de periodo_categoria_id (la carpeta). Se conservan porque los documentos anteriores a las carpetas no tienen periodo_categoria_id y porque agilizan los filtros.
