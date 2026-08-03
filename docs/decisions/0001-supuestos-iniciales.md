# ADR-0001: Supuestos iniciales para el MVP

- Estado: Aceptado provisionalmente
- Fecha: 2026-07-29
- Fuente: respuestas estándar autorizadas por el solicitante
- Revisión: cada supuesto puede sustituirse por una decisión confirmada de la empresa

## Respuestas provisionales

1. **Volumen del primer año:** hasta 50 usuarios internos, 100 empresas cliente, 300 marcas, 2,000 campañas y 100,000 archivos o registros de actividad. El diseño debe crecer sin cambiar el modelo de autorización.
2. **Usuarios y permisos:** administrador, gerente, colaborador, aprobador y auditor. El superadministrador queda reservado para operación técnica. Los permisos combinan rol, organización, empresa y asignación.
3. **Acceso externo:** el MVP será exclusivamente interno. El rol de cliente invitado se conserva en el modelo, pero no se habilita en la interfaz inicial.
4. **Marcas y plataformas:** una campaña pertenece a una sola empresa y una sola marca; puede ejecutarse en varias plataformas publicitarias.
5. **Tipos de campaña:** awareness, tráfico, leads, conversiones, engagement y otro configurable.
6. **KPI, monedas y reportes:** presupuesto, gasto, impresiones, alcance, clics, CTR, leads, conversiones, CPL, CPA y ROAS. Cada campaña usa una moneda ISO 4217; los totales no mezclan monedas sin una conversión explícita. El MVP incluye panel operativo y exportación CSV.
7. **Aprobaciones:** gerentes aprueban campañas; cambios operativos los aprueba un gerente o aprobador asignado. No habrá aprobación de clientes externos en el MVP.
8. **Cambios que requieren aprobación:** presupuesto, fechas, estado publicado/activo, creativos aprobados y segmentación. Correcciones de texto, tareas y comentarios no requieren aprobación.
9. **Doble aprobación:** se exige para cambios presupuestarios mayores al 20 % del presupuesto aprobado o marcados como riesgo alto. Los umbrales serán configurables.
10. **Flujos entre clientes:** existe un flujo predeterminado común, con posibilidad futura de sobrescribirlo por empresa cliente.
11. **Ausencia o rechazo:** el administrador puede reasignar una aprobación dejando auditoría. Un rechazo cierra la solicitud; una devolución permite corregir y reenviar una nueva revisión.
12. **Aplicación de cambios:** el responsable de la campaña aplica el cambio aprobado. Las campañas finalizadas solo pueden reabrirse por un gerente y la acción queda auditada.
13. **Gasto y KPI:** captura manual en el MVP, con fecha de corte, autor y fuente. Las integraciones automáticas quedan fuera del MVP.
14. **Migración:** se contempla una importación inicial desde CSV/Excel limpio. La depuración de datos históricos y conectores permanentes quedan fuera del MVP.
15. **Servicios externos:** Figma, Canva y Drive serán enlaces. Meta, Google Ads y TikTok no tendrán sincronización automática en el MVP.
16. **Archivos:** PDF, imágenes, documentos y hojas de cálculo; máximo 25 MB por archivo y 2 GB por campaña como política inicial. Se bloquean ejecutables y tipos no permitidos.
17. **Seguridad:** MFA obligatorio para administradores, gerentes y aprobadores; región de Supabase seleccionada por proximidad y requisitos de la empresa; retención inicial de auditoría de 24 meses. Todo acceso se protege con RLS, mínimo privilegio y registros de seguridad.
18. **Propiedad y operación:** Supabase, hosting, dominio, repositorio, correo y secretos deben pertenecer a la empresa. El responsable técnico mantiene el sistema durante el piloto y debe entregar documentación, accesos y procedimiento de respaldo antes de producción.

## Decisiones técnicas derivadas

- Supabase aporta PostgreSQL, Auth, Storage y Row Level Security.
- Next.js con TypeScript será la aplicación web y capa de servidor.
- El registro será solo por invitación; no habrá alta pública.
- Los valores sensibles y la `service_role` solo estarán disponibles en servidor.
- La organización se modela explícitamente aunque inicialmente exista una sola.
- Los cambios de campaña se aplican de forma transaccional y con control de versión.
- Graphify o `codebase-memory-mcp` se evaluará después del primer esqueleto funcional, cuando exista código suficiente para que el grafo sea útil.

## Condiciones para cambiar estos supuestos

Cada cambio debe registrar la decisión, su motivo, el impacto en alcance y las pruebas afectadas. Antes de producción deben confirmarse al menos: volumen real, matriz de permisos, umbrales de aprobación, retención, región, responsables operativos, RPO y RTO.
