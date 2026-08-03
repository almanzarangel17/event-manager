## Purpose

Define solicitudes de cambio atómicas, rutas de aprobación y aplicación trazable sin alterar directamente una campaña protegida.

## ADDED Requirements

### Requirement: Solicitud con cambios explícitos
El sistema SHALL representar cada modificación protegida como una solicitud que conserva valor anterior, valor propuesto, motivo, solicitante y versión base.

#### Scenario: Cambio de presupuesto y fecha
- **WHEN** un usuario solicita modificar presupuesto y fecha final en una misma operación
- **THEN** el sistema guarda ambos campos dentro de una solicitud atómica sin modificar todavía la campaña

### Requirement: Clasificación y ruta de aprobación
El sistema SHALL calcular el nivel de riesgo y la cantidad de aprobaciones requeridas a partir del tipo de cambio, porcentaje presupuestario y reglas activas.

#### Scenario: Aumento superior al umbral
- **WHEN** el presupuesto propuesto supera en más de 20 % el presupuesto aprobado
- **THEN** el sistema clasifica la solicitud para doble aprobación independiente

### Requirement: Decisiones inmutables
Cada aprobación, rechazo o devolución SHALL agregarse como una decisión nueva y una decisión previa no SHALL reemplazarse ni editarse.

#### Scenario: Solicitud devuelta
- **WHEN** un aprobador devuelve la solicitud con observaciones
- **THEN** el sistema conserva la revisión devuelta y requiere una nueva revisión antes de reenviarla

#### Scenario: Solicitud rechazada
- **WHEN** un aprobador rechaza con un motivo obligatorio
- **THEN** el sistema cierra esa solicitud sin aplicar cambios y notifica al solicitante

### Requirement: Reasignación auditada
Solo un administrador autorizado SHALL reasignar una aprobación pendiente y MUST indicar el motivo.

#### Scenario: Aprobador ausente
- **WHEN** un administrador reasigna el paso pendiente a otro aprobador elegible
- **THEN** el sistema conserva el aprobador anterior, el nuevo, el motivo, el actor y la fecha

### Requirement: Aplicación atómica e idempotente
El sistema SHALL aplicar todos los campos aprobados en una sola transacción, comprobar la versión base y producir el mismo resultado ante reintentos con la misma clave de idempotencia.

#### Scenario: Aplicación exitosa
- **WHEN** el responsable aplica una solicitud completamente aprobada cuya versión base sigue vigente
- **THEN** todos los campos se actualizan, la versión aumenta y la solicitud queda aplicada en una sola transacción

#### Scenario: Campaña cambió durante la revisión
- **WHEN** la versión actual de la campaña difiere de la versión base de la solicitud
- **THEN** el sistema no aplica ningún campo y marca el conflicto para conciliación
