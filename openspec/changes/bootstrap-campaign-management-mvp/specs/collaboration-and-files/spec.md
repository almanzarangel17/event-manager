## Purpose

Define colaboración contextual mediante tareas, comentarios, menciones, enlaces y archivos con controles de seguridad y cuotas.

## ADDED Requirements

### Requirement: Tareas relacionadas
El sistema SHALL permitir tareas asociadas a una campaña o solicitud con responsable, prioridad, estado y fecha límite.

#### Scenario: Cierre de tarea
- **WHEN** el responsable marca una tarea como completada
- **THEN** el sistema conserva la fecha, el actor y la evidencia opcional de finalización

### Requirement: Comentarios e historial
El sistema SHALL permitir comentarios en recursos autorizados, respuestas anidadas y menciones, conservando historial cuando un comentario sea editado.

#### Scenario: Edición de comentario
- **WHEN** un autor edita su comentario dentro de la ventana permitida
- **THEN** el sistema muestra la versión actual y conserva la versión anterior para auditoría

### Requirement: Enlaces externos seguros
El sistema SHALL validar, normalizar y etiquetar enlaces HTTPS antes de asociarlos a una campaña o solicitud.

#### Scenario: Esquema peligroso
- **WHEN** un usuario intenta guardar un enlace con un esquema no permitido
- **THEN** el sistema rechaza el enlace y no lo presenta como navegable

### Requirement: Carga de archivos controlada
El sistema SHALL aceptar solo tipos permitidos, máximo 25 MB por archivo y cuota inicial de 2 GB por campaña.

#### Scenario: Archivo ejecutable
- **WHEN** un usuario carga un ejecutable o un archivo cuyo tipo detectado no coincide con uno permitido
- **THEN** el sistema rechaza o pone en cuarentena el objeto y no lo hace descargable

#### Scenario: Archivo permitido
- **WHEN** un usuario autorizado carga un archivo válido dentro de la cuota
- **THEN** el sistema guarda el objeto en almacenamiento privado y registra nombre, tamaño, tipo detectado, hash y autor

### Requirement: Descarga autorizada
Los archivos SHALL permanecer privados y el sistema SHALL conceder acceso temporal solo después de comprobar permisos sobre el recurso relacionado.

#### Scenario: URL compartida vencida
- **WHEN** se utiliza una URL firmada después de su expiración
- **THEN** el almacenamiento deniega la descarga
