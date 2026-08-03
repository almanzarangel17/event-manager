## Purpose

Define información operativa, exportaciones y avisos accionables sin mezclar datos fuera del alcance del usuario.

## ADDED Requirements

### Requirement: Panel operativo autorizado
El sistema SHALL mostrar campañas, presupuesto, gasto, estados, tareas y aprobaciones únicamente dentro del alcance del usuario.

#### Scenario: Panel de colaborador
- **WHEN** un colaborador abre el panel
- **THEN** el sistema muestra solo campañas asignadas o expresamente accesibles y no calcula agregados con registros ocultos

### Requirement: Vista de trabajo personal
El sistema SHALL ofrecer una vista con tareas asignadas, aprobaciones pendientes y solicitudes que requieren acción del usuario.

#### Scenario: Aprobación pendiente
- **WHEN** se asigna al usuario un paso de aprobación
- **THEN** la solicitud aparece en su vista personal con prioridad y fecha límite

### Requirement: Exportación CSV segura
El sistema SHALL exportar en CSV los resultados filtrados que el usuario esté autorizado a consultar, indicando zona horaria, moneda y fecha de generación.

#### Scenario: Exportación filtrada
- **WHEN** un gerente exporta campañas activas de una empresa
- **THEN** el archivo contiene solo esas campañas y neutraliza valores que pudieran interpretarse como fórmulas de hoja de cálculo

### Requirement: Notificaciones deduplicadas
El sistema SHALL crear notificaciones internas para asignaciones, menciones, decisiones y vencimientos, evitando duplicados del mismo evento y destinatario.

#### Scenario: Reintento de evento
- **WHEN** el mismo evento se procesa más de una vez
- **THEN** el usuario recibe una sola notificación identificada por la clave de deduplicación

### Requirement: Métricas derivadas transparentes
El sistema SHALL identificar el periodo y fórmula usada para KPI derivados y SHALL indicar cuando faltan datos suficientes.

#### Scenario: ROAS sin ingresos
- **WHEN** una campaña no tiene ingresos reportados
- **THEN** el panel muestra ROAS como no disponible en lugar de cero
