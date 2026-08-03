## Context

El repositorio solo contenía la propuesta funcional; no existe código legado ni migración técnica obligatoria. Los supuestos provisionales están en `docs/decisions/0001-supuestos-iniciales.md` y los requisitos observables se encuentran en los siete delta specs de este cambio.

El MVP es una herramienta interna para una empresa que administra campañas de múltiples clientes. Aunque inicialmente habrá una organización, el aislamiento organizacional se conserva para evitar una migración de autorización futura. El equipo necesita minimizar infraestructura y costo operativo sin sacrificar transacciones, auditoría o control de acceso.

## Goals / Non-Goals

**Goals:**

- Mantener una arquitectura desplegable por un equipo pequeño.
- Hacer que PostgreSQL y RLS constituyan la última barrera de autorización.
- Encapsular cambios protegidos y aprobaciones en transacciones idempotentes.
- Separar código de interfaz, reglas de dominio y acceso privilegiado.
- Permitir pruebas locales reproducibles de migraciones, RLS y flujos críticos.
- Diseñar límites operativos que puedan ajustarse sin reescribir el dominio.

**Non-Goals:**

- Sincronización con APIs publicitarias en el MVP.
- Portal para clientes externos.
- Conversión automática entre monedas.
- Antivirus empresarial embebido durante el prototipo; se mantiene el estado de análisis y la integración se exige antes de admitir archivos no confiables en producción.
- Microservicios, colas dedicadas o un motor BPM independiente.
- Analítica histórica de gran escala o almacén de datos separado.

## Decisions

### Aplicación modular en Next.js con TypeScript

La interfaz y la capa HTTP se construirán como una aplicación Next.js con App Router. Los componentes de servidor leerán datos y las mutaciones pasarán por acciones de servidor o route handlers que validen entrada y autorización. La lógica de dominio vivirá en módulos independientes del framework.

Esto reduce despliegues y observabilidad fragmentada. Se descartan inicialmente microservicios porque aumentan coordinación, secretos, red y fallos parciales sin aportar valor al volumen previsto. Si las integraciones publicitarias futuras exigen trabajos largos, se extraerán trabajadores asíncronos detrás de contratos de eventos.

### Supabase como plataforma de datos

Supabase suministrará PostgreSQL, Auth, Storage y entornos separados. PostgreSQL encaja con las relaciones, restricciones, agregados y transacciones del dominio. MongoDB no se utilizará porque solicitudes, pasos de aprobación y aplicación atómica se expresan mejor con claves foráneas y transacciones relacionales.

El cliente con clave publicable solo accederá a recursos cubiertos por RLS. La `service_role` se reserva para procesos controlados de servidor, como invitaciones administrativas, y nunca se expone al navegador.

### Identidad de organización y autorización por funciones SQL

Todas las entidades de negocio tendrán `organization_id`. `memberships` relacionará `auth.users` con organización, rol, estado y alcance. Las políticas RLS usarán funciones SQL estables y probadas como `is_org_member`, `has_role` y `can_access_company`.

Se elige RBAC con alcance en lugar de permisos individuales por registro como modelo principal. Las asignaciones de campaña complementan, pero no sustituyen, la membresía. Las funciones con `security definer` tendrán `search_path` fijado y privilegios mínimos.

### Registro solo por invitación

No habrá pantalla pública de registro. Una operación administrativa de servidor creará una invitación, asignará membresía pendiente y enviará un vínculo de un solo uso. Al aceptarlo se activa la membresía. Los roles privilegiados deberán completar MFA.

### Modelo relacional y borrado lógico

Las tablas principales serán:

- `organizations`, `profiles`, `memberships`, `membership_company_scopes`
- `companies`, `brands`, `platforms`
- `campaigns`, `campaign_platforms`, `campaign_metrics`
- `change_requests`, `change_request_fields`, `approval_steps`, `approval_decisions`
- `tasks`, `comments`, `comment_versions`, `links`
- `files`, `notifications`, `audit_events`, `idempotency_keys`

Los registros de negocio usarán UUID, marcas de tiempo UTC, `created_by`, versión entera y `archived_at` cuando aplique. Se preferirá archivo lógico sobre borrado. Los códigos legibles se generarán en base de datos y serán únicos dentro de la organización.

### Máquina de estados explícita

Los estados de campaña y solicitud serán tipos o tablas controladas y las transiciones se validarán en funciones de dominio. La UI no podrá establecer cualquier estado directamente.

Campaña: `draft`, `pending_approval`, `approved`, `scheduled`, `active`, `paused`, `completed`, `cancelled`, `archived`.

Solicitud: `draft`, `submitted`, `in_review`, `returned`, `approved`, `rejected`, `conflict`, `applied`, `cancelled`.

Una solicitud devuelta conserva su revisión; el reenvío crea una nueva revisión lógica. Las decisiones son append-only.

### Aplicación de cambios mediante RPC transaccional

Una función PostgreSQL `apply_change_request` recibirá solicitud, versión esperada y clave de idempotencia. Bloqueará la solicitud y campaña, verificará aprobaciones, permisos, versión y campos permitidos; aplicará todos los valores o ninguno; incrementará la versión; cerrará la solicitud; y emitirá auditoría.

No se implementará la aplicación como varias peticiones desde el navegador porque un fallo intermedio podría dejar presupuesto y fechas en estados incoherentes.

### Métricas como observaciones fechadas

`campaign_metrics` almacenará periodo, fecha de corte, fuente, plataforma opcional y valores base. CTR, CPL, CPA y ROAS se calcularán a partir de valores base y se presentarán como no disponibles cuando falte un denominador válido. Los agregados se separarán por moneda.

### Archivos privados con metadatos en PostgreSQL

Los binarios se almacenarán en buckets privados con claves no predecibles; PostgreSQL conservará metadatos, hash, clasificación y estado de análisis. La carga utilizará un contrato de dos pasos y la descarga URLs firmadas breves después de autorización.

Se validarán tamaño, extensión declarada y tipo detectado. En producción, los archivos permanecerán en cuarentena hasta que el adaptador antivirus los marque como limpios. Los enlaces externos se tratarán como metadatos, no como archivos importados.

### Auditoría transaccional

Las operaciones sensibles insertarán `audit_events` dentro de la misma transacción que el cambio de negocio. La aplicación normal no tendrá permisos para actualizar o eliminar auditoría. Los eventos almacenarán cambios filtrados, correlación y resultado, nunca secretos.

Para el MVP se evita una cadena criptográfica que complicaría recuperación y particionado. Puede añadirse posteriormente si la evaluación de cumplimiento exige evidencia contra administradores de base de datos.

### Rate limiting en capas

La primera capa estará en el proveedor de borde/hosting por IP y ruta. La segunda usará identidad y operación en servidor. Límites iniciales:

- Inicio de sesión: 5 intentos por 15 minutos por IP y correo normalizado.
- Recuperación e invitación: 3 por hora por destinatario; 20 por hora por administrador.
- Lecturas autenticadas: 120 por minuto por usuario.
- Mutaciones: 30 por minuto por usuario.
- Exportaciones: 5 por hora por usuario.
- Cargas: 20 archivos o 250 MB por hora por usuario, además de cuotas de campaña.

Los valores serán configuración, no constantes dispersas. Las mutaciones críticas usarán idempotencia. Los límites de Supabase no sustituyen los límites de negocio.

### Validación, errores y observabilidad

Los contratos se validarán en servidor con esquemas TypeScript. Los errores públicos tendrán código estable, mensaje seguro y `request_id`; el detalle interno irá a logs estructurados con redacción. Se medirán latencia, tasa de error, rechazos RLS, 429, fallos de autenticación, colas de aprobación y consumo de almacenamiento.

### Entornos y migraciones

Habrá Supabase local para desarrollo y proyectos separados para staging y producción. Toda modificación de esquema, función o política será una migración versionada. CI levantará una base limpia, aplicará migraciones, generará tipos, ejecutará lint, pruebas y build.

Los secretos se inyectarán por entorno. `.env.example` documentará nombres sin valores. La empresa será propietaria de proyectos, dominio, repositorio y credenciales.

### Estrategia de pruebas

- Unitarias para validación, cálculo de KPI y máquinas de estado.
- Integración para funciones transaccionales e idempotencia.
- Matriz RLS positiva y negativa por rol, organización, empresa y asignación.
- End-to-end para invitación, campaña, solicitud, aprobación, conflicto y aplicación.
- Pruebas de archivos, límites, exportación segura y redacción de logs.

Graphify o `codebase-memory-mcp` no se incorpora todavía: su valor aparece cuando exista suficiente estructura de código para analizar dependencias y su operación introduce otro servicio e índice que mantener.

## Risks / Trade-offs

- [Políticas RLS complejas pueden ocultar fallos funcionales] → Mantener funciones pequeñas, matriz automatizada por rol y pruebas negativas obligatorias.
- [Una sola aplicación puede acumular acoplamiento] → Aplicar límites por módulo de dominio y prohibir acceso cruzado directo fuera de contratos.
- [Supabase crea dependencia de plataforma] → Usar PostgreSQL estándar, migraciones portables y aislar Auth/Storage detrás de adaptadores.
- [Rate limiting en memoria no funciona entre instancias] → Usar el proveedor de borde o un almacén compartido en staging/producción.
- [Métricas manuales pueden contener errores] → Guardar fuente, autor, fecha de corte e historial; añadir importación validada después.
- [URLs firmadas pueden compartirse mientras estén vigentes] → Expiración breve, buckets privados y auditoría de emisión.
- [El plan gratuito puede no cubrir respaldo, retención o almacenamiento] → Confirmar costos y capacidad antes del piloto con datos reales.
- [Supuestos provisionales pueden cambiar] → ADR versionado y delta OpenSpec para toda modificación observable.

## Migration Plan

1. Crear el esqueleto Next.js y Supabase local sin conectar producción.
2. Aplicar migraciones base, datos semilla y políticas RLS; ejecutar la matriz de aislamiento.
3. Implementar autenticación por invitación y catálogo.
4. Implementar campañas y métricas.
5. Implementar solicitudes, aprobaciones y RPC transaccional.
6. Añadir colaboración, archivos, paneles, notificaciones y exportación.
7. Configurar staging, observabilidad, límites y pruebas end-to-end.
8. Importar un conjunto piloto anonimizado y validar con usuarios internos.
9. Confirmar retención, región, RPO/RTO, responsables y restauración.
10. Desplegar producción con migración hacia adelante.

Cada migración destructiva necesitará respaldo verificado y un plan particular. Durante el MVP, el rollback preferido será desplegar una versión de aplicación compatible y aplicar una migración correctiva; no se revertirán migraciones que ya hayan transformado datos sin verificar primero el impacto.

## Open Questions

- Valores finales de RPO y RTO, que deben cerrarse antes de producción.
- Proveedor de correo transaccional y hosting, que pueden seleccionarse antes de implementar staging.
- Proveedor antivirus, que debe seleccionarse antes de permitir cargas de usuarios no confiables en producción.
