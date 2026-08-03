## 1. Fundaciones del repositorio

- [x] 1.1 Crear la aplicación Next.js con TypeScript, App Router, Tailwind y scripts reproducibles
- [x] 1.2 Añadir configuración estricta de TypeScript, lint, formato y validación de variables de entorno
- [x] 1.3 Organizar módulos de dominio, componentes, infraestructura, pruebas y utilidades compartidas
- [x] 1.4 Añadir `.env.example`, política de secretos y guía de desarrollo local
- [x] 1.5 Inicializar Supabase local y documentar proyectos separados para desarrollo, staging y producción
- [x] 1.6 Configurar CI para instalar, validar tipos, lint, probar y compilar

## 2. Esquema y autorización base

- [x] 2.1 Crear enums, dominios, funciones auxiliares y extensiones PostgreSQL requeridas
- [x] 2.2 Crear organizaciones, perfiles, membresías y alcances por empresa con claves e índices
- [x] 2.3 Crear empresas, marcas y catálogo de plataformas con archivo lógico
- [x] 2.4 Crear funciones de autorización con `search_path` seguro y privilegios mínimos
- [x] 2.5 Habilitar RLS y políticas iniciales para identidad y catálogo
- [x] 2.6 Crear semillas locales de dos organizaciones, roles y alcances para probar aislamiento
- [x] 2.7 Implementar pruebas positivas y negativas de RLS para organización, empresa y rol

## 3. Identidad y administración

- [x] 3.1 Configurar clientes Supabase de navegador y servidor con sesiones mediante cookies
- [x] 3.2 Implementar inicio, cierre, recuperación y renovación segura de sesión
- [x] 3.3 Eliminar registro público e implementar invitación administrativa de un solo uso
- [x] 3.4 Implementar activación, suspensión y cambio auditado de membresías
- [x] 3.5 Implementar enrolamiento y verificación MFA para roles privilegiados
- [x] 3.6 Crear navegación y protección de rutas según la organización activa
- [x] 3.7 Probar invitación, sesión suspendida, MFA y accesos fuera de alcance

## 4. Catálogo de clientes

- [x] 4.1 Implementar contratos y servicios para empresas, marcas y plataformas
- [x] 4.2 Crear pantallas de listado, alta, edición, detalle, archivo y restauración de empresas
- [x] 4.3 Crear pantallas equivalentes para marcas respetando su empresa
- [x] 4.4 Implementar administración del catálogo de plataformas
- [x] 4.5 Probar duplicados normalizados, archivo con historial y aislamiento entre clientes

## 5. Campañas y métricas

- [x] 5.1 Crear tablas de campañas, asignaciones, plataformas y métricas con restricciones e índices
- [x] 5.2 Implementar códigos legibles, versión de concurrencia y transiciones válidas
- [x] 5.3 Añadir políticas RLS para campañas, asignaciones, plataformas y métricas
- [x] 5.4 Implementar contratos y servicios de creación, consulta, edición, archivo y reapertura
- [x] 5.5 Crear listado filtrable y formulario de campaña con errores de validación accesibles
- [x] 5.6 Crear detalle de campaña con plataformas, presupuesto, actividad y estados
- [x] 5.7 Implementar captura manual histórica y cálculos seguros de CTR, CPL, CPA y ROAS
- [x] 5.8 Probar monedas separadas, marca incorrecta, transiciones y edición concurrente

## 6. Solicitudes y aprobaciones

- [x] 6.1 Crear tablas de solicitudes, revisiones, campos, pasos y decisiones append-only
- [x] 6.2 Implementar clasificación de riesgo y doble aprobación por umbral configurable
- [x] 6.3 Implementar envío, devolución, reenvío, aprobación, rechazo y reasignación auditada
- [x] 6.4 Implementar RLS y separación de funciones para solicitantes y aprobadores
- [x] 6.5 Crear la RPC transaccional e idempotente `apply_change_request`
- [x] 6.6 Crear interfaces para comparar valores, decidir y resolver conflictos de versión
- [x] 6.7 Probar autoaprobación, doble aprobación, decisiones inmutables, reintentos y rollback atómico

## 7. Colaboración y archivos

- [x] 7.1 Crear tablas y políticas para tareas, comentarios, versiones, menciones y enlaces
- [x] 7.2 Implementar servicios e interfaces de tareas y comentarios contextuales
- [x] 7.3 Validar y normalizar enlaces HTTPS con protección contra esquemas peligrosos
- [x] 7.4 Crear bucket privado y tablas de archivos, cuotas, hashes y estados de análisis
- [x] 7.5 Implementar carga validada, cuarentena y descarga mediante URL firmada breve
- [x] 7.6 Añadir interfaz de archivos y estados claros de carga, rechazo y análisis
- [x] 7.7 Probar historial de comentarios, tipos MIME, cuotas y descarga fuera de alcance

## 8. Paneles, exportaciones y notificaciones

- [x] 8.1 Crear consultas autorizadas para panel general y vista de trabajo personal
- [x] 8.2 Implementar panel con agregados separados por moneda y estados sin datos
- [x] 8.3 Implementar exportación CSV filtrada con neutralización de fórmulas
- [x] 8.4 Crear modelo y productor de notificaciones internas con deduplicación
- [x] 8.5 Crear bandeja de notificaciones, lectura y enlaces al recurso autorizado
- [x] 8.6 Probar ausencia de agregados ocultos, CSV seguro y reintento de notificaciones

## 9. Seguridad, auditoría y operación

- [x] 9.1 Crear auditoría append-only y conectarla transaccionalmente a operaciones sensibles
- [x] 9.2 Añadir identificadores de petición, errores públicos estables y logs estructurados redactados
- [x] 9.3 Implementar rate limiting configurable por IP, identidad y operación
- [x] 9.4 Añadir idempotencia a mutaciones críticas y límites de paginación y cuerpo
- [x] 9.5 Configurar cabeceras de seguridad, política de contenido y protección CSRF aplicable
- [x] 9.6 Crear alertas y métricas para errores, 429, autenticación, RLS, almacenamiento y aprobaciones
- [x] 9.7 Ejecutar análisis de dependencias y verificar que el cliente no contiene secretos
- [x] 9.8 Documentar respuesta a incidentes, rotación de secretos y mantenimiento

## 10. Calidad, piloto y producción

- [x] 10.1 Completar pruebas unitarias y de integración de todos los contratos de los specs
- [x] 10.2 Automatizar flujos end-to-end de invitación, campaña, cambio, aprobación, conflicto y aplicación
- [x] 10.3 Crear importador piloto CSV/Excel con validación, vista previa y reporte de errores
- [x] 10.4 Ejecutar pruebas de accesibilidad, rendimiento y abuso con los volúmenes previstos
- [x] 10.5 Preparar staging con datos anonimizados y criterios de aceptación trazables
- [ ] 10.6 Confirmar región, retención, RPO, RTO, propietarios y costos recurrentes
- [x] 10.7 Seleccionar e integrar antivirus antes de admitir archivos no confiables en producción
- [x] 10.8 Configurar respaldo de base y objetos y documentar una restauración verificada
- [ ] 10.9 Resolver hallazgos críticos o altos y obtener aprobación del responsable de negocio
- [ ] 10.10 Desplegar producción, comprobar telemetría y realizar la entrega operativa
