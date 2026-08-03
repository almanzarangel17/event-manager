## Purpose

Define el ciclo de vida, presupuesto, métricas, plataformas y control de concurrencia de las campañas operativas.

## ADDED Requirements

### Requirement: Creación válida de campaña
El sistema SHALL crear campañas con empresa, marca de esa empresa, responsable, tipo, fechas, moneda ISO 4217 y presupuesto no negativo.

#### Scenario: Campaña válida
- **WHEN** un usuario autorizado envía todos los datos obligatorios y la fecha final no precede a la inicial
- **THEN** el sistema crea un borrador con código único, versión inicial y evento de auditoría

#### Scenario: Marca de otra empresa
- **WHEN** la marca indicada no pertenece a la empresa seleccionada
- **THEN** el sistema rechaza la creación sin guardar una campaña parcial

### Requirement: Estados independientes
La campaña SHALL mantener un estado propio separado del estado de cualquier solicitud de cambio.

#### Scenario: Cambio en revisión
- **WHEN** una solicitud presupuestaria entra en revisión para una campaña activa
- **THEN** la campaña permanece activa y la solicitud muestra su propio estado pendiente

### Requirement: Transiciones controladas
El sistema SHALL permitir únicamente transiciones de campaña definidas y SHALL requerir autorización reforzada para reabrir una campaña finalizada.

#### Scenario: Reapertura por gerente
- **WHEN** un gerente autorizado reabre una campaña finalizada e indica un motivo
- **THEN** el sistema actualiza el estado, incrementa la versión y registra actor, motivo y hora

### Requirement: Captura manual de KPI
El sistema SHALL registrar mediciones manuales con periodo, fecha de corte, plataforma opcional, fuente y autor, sin sobrescribir mediciones históricas.

#### Scenario: Nueva medición
- **WHEN** un colaborador autorizado registra gasto, impresiones, clics y conversiones para un periodo
- **THEN** el sistema conserva la medición como un registro fechado y recalcula los indicadores derivados aplicables

### Requirement: Integridad monetaria
El sistema SHALL conservar la moneda de cada campaña y SHALL evitar sumar importes de monedas diferentes sin una conversión explícita y fechada.

#### Scenario: Panel con monedas múltiples
- **WHEN** un panel incluye campañas en DOP y USD sin tasas configuradas
- **THEN** el sistema presenta subtotales separados por moneda

### Requirement: Concurrencia optimista
Las modificaciones SHALL incluir la versión conocida por el usuario y SHALL rechazarse si otra operación ya cambió el registro.

#### Scenario: Edición obsoleta
- **WHEN** un usuario guarda una campaña usando una versión anterior a la vigente
- **THEN** el sistema rechaza la escritura y devuelve una señal de conflicto para recargar o conciliar
