# Plan de desarrollo — Festival de Barrio

## 1. Objetivo y referencia funcional

Construir una aplicación Flutter para coordinar ediciones de un festival vecinal. Cada edición reúne una agenda colaborativa, miembros con permisos, gastos compartidos, balance y documentos privados.

El dominio del proyecto es **Festival de Barrio**. El archivo `festival_de_barrio_supabase_corregido.sql` es el contrato principal del backend: nombres de tablas, categorías, funciones RPC, vista de balance y políticas de seguridad. `enunciado.md` aporta los requisitos comunes de calidad, colaboración, validaciones, estados de interfaz, demostración y entrega.

La aplicación deberá permitir que una misma cuenta participe en varias ediciones con roles distintos:

| Acción | Propietario | Editor | Lector |
| --- | --- | --- | --- |
| Consultar edición, contenido y miembros | Sí | Sí | Sí |
| Crear actividades, gastos y documentos | Sí | Sí | No |
| Editar o eliminar elementos propios | Sí | Sí | No |
| Editar o eliminar cualquier elemento | Sí | No | No |
| Gestionar edición, invitaciones y roles | Sí | No | No |

Las restricciones de seguridad se aplican en Supabase. Flutter solo adapta las acciones visibles a cada rol.

## 2. Módulo de base técnica y autenticación

### Alcance

- Inicializar Supabase mediante `SUPABASE_URL` y `SUPABASE_ANON_KEY` como variables de compilación.
- Gestionar registro, inicio de sesión, recuperación de contraseña, cierre de sesión y restauración de sesión.
- Usar `profiles` para el nombre visible, creado por el trigger `handle_new_auth_user` a partir de los metadatos de Auth.
- Mostrar una pantalla de configuración cuando falten credenciales de Supabase.
- Limpiar el estado de la cuenta anterior al cerrar sesión y explicar los errores de autenticación o sesión caducada.

### Archivos y contratos

- `lib/main.dart` inicializa Supabase.
- `lib/app/` decide entre configuración, autenticación y lista de ediciones.
- `lib/features/auth/` concentra formularios y mensajes de Auth.
- Nunca incluir claves `service_role` en Flutter ni en el repositorio.

### Criterios de aceptación

- La creación de cuenta genera un perfil con nombre visible.
- Con sesión válida, la aplicación abre directamente «Mis ediciones».
- La recuperación solicita un correo válido y confirma el envío del enlace.

## 3. Módulo de ediciones, miembros e invitaciones

### Ediciones

- Crear ediciones con título, recinto, fecha de inicio, fecha de fin y descripción opcional mediante `create_festival_edition`.
- Mostrar ediciones activas y archivadas, ordenadas por fecha de inicio, incluyendo el rol de la persona actual.
- El propietario puede archivar y reactivar mediante `archive_festival_edition` y `reactivate_festival_edition`.
- Una edición archivada conserva la lectura para sus miembros y rechaza escrituras.
- Al modificar fechas, `validate_edition_date_change` debe impedir que actividades existentes queden fuera del intervalo.

### Miembros e invitaciones

- Mostrar miembros de `edition_members` con nombre visible y rol.
- El propietario crea invitaciones de editor o lector mediante `create_edition_invitation`.
- Generar un token aleatorio de al menos 24 caracteres, compartirlo como código y guardar solo su hash en la base de datos.
- Aceptar el código mediante `accept_edition_invitation`; la cuenta autenticada debe coincidir con el correo invitado.
- Mostrar invitaciones pendientes, utilizadas, revocadas o caducadas; permitir revocar pendientes y cambiar el rol de miembros no propietarios.
- La aceptación debe ser idempotente: repetirla desde la misma cuenta devuelve la edición existente sin duplicar el miembro.

### Criterios de aceptación

- Una persona ajena no puede aceptar una invitación dirigida a otro correo.
- Un cambio de editor a lector bloquea la siguiente escritura de esa cuenta.
- Archivar una edición bloquea la aceptación de nuevas invitaciones.

## 4. Módulo de agenda colaborativa

### Datos y validación

- Usar `activities` con título, fecha, hora de inicio, hora de fin opcional, categoría, ubicación y notas.
- Mantener las categorías SQL: `sound_check`, `workshop`, `performance`, `setup`, `teardown`, `meeting` y `other`.
- Validar que la fecha esté entre las fechas de la edición y que la hora de fin sea posterior a la de inicio.
- Guardar el autor en `created_by` para aplicar las reglas de propietario y editor.

### Interfaz y sincronización

- Agrupar por día, ordenar por hora y filtrar por categoría.
- Mostrar estado vacío para el filtro o día sin actividades.
- Suscribirse a cambios de `activities` mediante Supabase Realtime.
- Recargar al recuperar conexión o volver a la pantalla para cubrir cambios recibidos mientras no había suscripción activa.

### Criterios de aceptación

- Una editora retrasa una prueba de sonido y la otra sesión abierta recibe el cambio sin recarga manual.
- Un lector no puede crear, actualizar ni eliminar actividades, incluso con una petición directa.

## 5. Módulo de gastos, repartos y balance

### Gastos y reparto

- Usar `expenses` y `expense_splits`; todos los importes se guardan como `amount_cents` enteros.
- Cada gasto incluye concepto, fecha, categoría, pagador, autor y participantes del reparto.
- Mantener las categorías SQL: alquiler de equipo, cartelería, decoración, material de taller, proveedor, transporte, comida y otros.
- Ofrecer dos modalidades:
  - **A partes iguales:** repartir el resto de céntimos en el orden de selección.
  - **Personalizado:** validar en la interfaz y en `save_edition_expense` que los importes sumen exactamente el total.
- Guardar gasto y reparto en una sola llamada RPC a `save_edition_expense`; editar y eliminar mediante las funciones SQL previstas.
- Permitir filtrar por categoría y por persona pagadora.

### Balance

- Consultar `edition_balances` para mostrar por miembro: pagado, asignado y saldo.
- Calcular y presentar `saldo = pagado - asignado`.
- Usar las etiquetas «Debe recibir», «Debe aportar» y «Al día», además de formato monetario español.
- La suma de saldos debe ser siempre cero.

### Criterios de aceptación

- Dividir 10,00 EUR entre tres personas da 3,34 EUR, 3,33 EUR y 3,33 EUR según el orden de selección.
- Rechazar un reparto de 19,99 EUR para un gasto de 20,00 EUR sin crear registros parciales.
- El alquiler de 150,00 EUR pagado por una editora y dividido entre tres organizadores da +100,00 EUR, -50,00 EUR y -50,00 EUR.

## 6. Módulo de documentos privados

### Flujo de archivos

- Usar el bucket privado `festival-documents`.
- Aceptar PDF, JPEG y PNG de hasta 10 MB.
- Seguir la ruta `edition_id/user_id/document_id/nombre_archivo` definida por el esquema SQL.
- Subir primero el objeto a Storage y después crear el metadato en `edition_documents`.
- Si falla el guardado de metadatos tras una subida, eliminar el objeto cargado para no dejar archivos huérfanos.
- Abrir documentos con URL firmada de duración limitada; permitir eliminar según rol y autor.

### Seguridad

- La lectura depende de pertenecer a la edición.
- El propietario puede eliminar cualquier documento; un editor solo puede eliminar los suyos.
- Una cuenta ajena no puede listar, descargar ni usar una ruta conocida para abrir el archivo.

### Criterios de aceptación

- Una subida fallida permite reintentar y no deja metadatos visibles sin archivo.
- Una cuenta ajena recibe rechazo al intentar abrir un presupuesto privado.

## 7. Backend, migraciones y seguridad

### Esquema y operaciones atómicas

- Mantener como entidades centrales: `profiles`, `festival_editions`, `edition_members`, `edition_invitations`, `activities`, `expenses`, `expense_splits` y `edition_documents`.
- Versionar el SQL en tres migraciones: esquema base, operaciones transaccionales y seguridad/Storage/Realtime.
- Conservar como operaciones atómicas:
  - `create_festival_edition`
  - `accept_edition_invitation`
  - `save_edition_expense`
- Mantener las restricciones de membresía única, reparto único por usuario, importes positivos, pertenencia del pagador y participantes y fechas válidas.

### RLS, Storage y Realtime

- Activar RLS en todas las tablas públicas expuestas a Flutter.
- Aplicar las funciones `is_edition_member`, `has_edition_role` y `edition_is_active` en las políticas y RPC.
- Mantener políticas de Storage ligadas a `edition_members` y al estado activo de la edición.
- Publicar `activities` en `supabase_realtime`.

### Criterios de aceptación

- Una petición directa de escritura por una cuenta lectora falla.
- Una escritura contra una edición archivada falla y no altera datos.
- Las llamadas RPC validan la identidad autenticada y no confían solo en las restricciones de la interfaz.

## 8. Pruebas, demostración y entrega

### Pruebas automatizadas

- Pruebas unitarias para reparto igualitario, reparto personalizado, cálculo de saldo y conservación exacta de céntimos.
- Pruebas de integración de RPC para creación de edición, aceptación idempotente, gastos transaccionales y cambios de rol.
- Pruebas de seguridad para escritura de lector y descarga desde cuenta ajena.
- Pruebas de interfaz para formularios, carga, vacío, error, recuperación y doble pulsación de acciones críticas.

### Datos y recorrido de demostración

1. Preparar cuentas de propietario, editora, lectora y cuenta externa.
2. Crear una edición principal compartida y otra privada.
3. Invitar y aceptar a la editora desde una segunda sesión.
4. Editar una prueba de sonido de 16:00 a 17:00 y comprobar Realtime en la primera sesión.
5. Registrar el alquiler de equipo de 150,00 EUR y comprobar los tres saldos.
6. Abrir un presupuesto como miembro y comprobar el rechazo desde la cuenta externa.
7. Archivar la edición y verificar el acceso de solo lectura.

### Entrega

- Repositorio Flutter funcional.
- Migraciones SQL ejecutables desde cero.
- `README.md` con configuración, credenciales de compilación y pasos de arranque.
- Documento breve del modelo de datos y decisiones de seguridad.
- Cuentas y datos de demostración reproducibles.
- Resultados de pruebas o pasos de validación reproducibles.

## 9. Orden recomendado de implementación

1. Configurar Supabase, ejecutar migraciones y validar Auth y perfiles.
2. Completar creación, listado, archivado y lectura de ediciones.
3. Implementar miembros e invitaciones antes de probar roles con varias cuentas.
4. Completar agenda y Realtime.
5. Implementar primero la lógica de centavos y reparto, después formularios, lista y balance.
6. Añadir documentos privados y comprobar Storage con cuenta externa.
7. Crear pruebas, datos de demostración y revisar el recorrido final en dos dispositivos o navegadores.
