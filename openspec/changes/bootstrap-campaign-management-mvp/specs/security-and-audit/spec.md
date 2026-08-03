## Purpose

Define controles transversales para proteger datos, APIs, archivos y evidencia operativa durante todo el ciclo del MVP.

## ADDED Requirements

### Requirement: Autorización en la capa de datos
Toda tabla expuesta a usuarios SHALL tener Row Level Security habilitado y políticas de mínimo privilegio; una interfaz oculta no SHALL considerarse un control de acceso.

#### Scenario: Consulta directa no autorizada
- **WHEN** un usuario autenticado consulta directamente una tabla fuera de su alcance
- **THEN** la base de datos no devuelve filas protegidas

### Requirement: Operaciones privilegiadas en servidor
Las credenciales administrativas y la clave `service_role` MUST permanecer fuera del navegador y solo SHALL usarse en operaciones de servidor explícitamente autorizadas.

#### Scenario: Compilación del cliente
- **WHEN** se genera el paquete del navegador
- **THEN** el paquete no contiene secretos, claves administrativas ni cadenas de conexión privadas

### Requirement: Auditoría append-only
El sistema SHALL registrar acciones sensibles con organización, actor, acción, entidad, resultado, fecha UTC, petición y cambios filtrados; usuarios ordinarios no SHALL editar ni borrar estos eventos.

#### Scenario: Cambio de permisos
- **WHEN** un administrador cambia el rol o alcance de una membresía
- **THEN** se agrega un evento de auditoría con antes y después sin incluir tokens o secretos

### Requirement: Límites de peticiones
El sistema SHALL aplicar límites por identidad, IP y operación, con políticas más estrictas para autenticación, invitaciones, exportaciones y cargas.

#### Scenario: Límite excedido
- **WHEN** un cliente supera el límite aplicable dentro de la ventana
- **THEN** el sistema rechaza temporalmente nuevas solicitudes con estado 429 y un tiempo de reintento, sin ejecutar efectos parciales

### Requirement: Validación y protección contra abuso
El sistema SHALL validar entradas en servidor, limitar tamaño y complejidad de consultas, usar paginación acotada y proteger operaciones mutables contra reenvío o falsificación.

#### Scenario: Página excesiva
- **WHEN** un usuario solicita más elementos que el máximo permitido
- **THEN** el sistema reduce o rechaza la página según el contrato documentado

### Requirement: Retención y minimización
El sistema SHALL conservar auditoría durante 24 meses como valor inicial, SHALL minimizar datos sensibles y SHALL evitar registrar contraseñas, tokens, cookies o contenido binario.

#### Scenario: Registro de error
- **WHEN** una operación falla por una credencial inválida
- **THEN** el registro conserva contexto técnico y correlación sin almacenar la credencial recibida

### Requirement: Recuperación verificable
Antes de producción, el sistema MUST contar con respaldos de base de datos y objetos, responsables definidos y una prueba documentada de restauración.

#### Scenario: Verificación previa a producción
- **WHEN** se evalúa la preparación para desplegar a producción
- **THEN** la salida se bloquea si no existe evidencia reciente de restauración o si RPO y RTO siguen sin aprobar
