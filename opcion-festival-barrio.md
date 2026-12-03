# Proyecto elegido: Festival de Barrio

## Decision

El proyecto seleccionado es **Festival de Barrio — Coordinación de un evento vecinal**.

Las demás opciones se descartan y no forman parte de la propuesta ni de la entrega:

- Piso en Común.
- Viaje en Común.
- Rodaje en Equipo.
- Temporada de Club.

## Descripcion

La aplicacion se utilizara para coordinar las ediciones de un festival organizado por una asociacion vecinal. Permitira crear una agenda compartida, registrar gastos y repartos, guardar documentos privados y consultar el balance final.

El proyecto se desarrollara con Flutter y Supabase. Supabase proporcionara autenticacion, PostgreSQL, almacenamiento privado de archivos, RLS y sincronizacion en tiempo real.

El usuario principal sera el miembro del equipo organizador que cree una edicion del festival. Podra invitar a otras cuentas como editores o lectores y repartir los gastos entre los organizadores correspondientes.

## Caso principal

Una asociacion organiza un festival de fin de semana.

- Se crea una edicion con nombre, recinto y fechas que incluyan montaje y retirada.
- La responsable invita a otra editora y a lectores del equipo.
- Una editora cambia la prueba de sonido de las 16:00 a las 17:00.
- Otra sesion abierta ve inmediatamente el cambio.
- Se registra un alquiler de equipo de 150 EUR pagado por la editora y repartido entre tres organizadores.
- Los saldos son 100 EUR para quien pago y -50 EUR para cada uno de los otros dos organizadores.
- Una cuenta ajena al festival intenta abrir el presupuesto de un proveedor y recibe un rechazo.

## Objetivos

- Construir una aplicacion movil con flujos completos y estados de carga, error y recuperacion.
- Modelar ediciones, miembros, actividades, gastos, repartos y documentos.
- Aplicar permisos por edicion mediante Row Level Security.
- Ejecutar operaciones atomicas para crear una edicion, aceptar una invitacion y guardar gastos.
- Verificar la colaboracion simultanea desde varias cuentas y dispositivos.
- Mantener el importe exacto de cada gasto y balance en centimos.

## Roles y permisos

Una cuenta puede participar en varias ediciones con permisos distintos.

| Accion | Propietario | Editor | Lector |
|---|---:|---:|---:|
| Consultar la edicion, miembros y contenido | Si | Si | Si |
| Crear actividades, gastos y documentos | Si | Si | No |
| Editar o eliminar elementos propios | Si | Si | No |
| Editar o eliminar cualquier actividad, gasto o documento | Si | No | No |
| Editar los datos generales | Si | No | No |
| Crear o revocar invitaciones | Si | No | No |
| Cambiar el rol de otro miembro | Si | No | No |
| Archivar o reactivar la edicion | Si | No | No |

Los lectores tambien podran aparecer en el reparto de gastos aunque no puedan crear ni modificar gastos.

Supabase debera aplicar los mismos permisos en las peticiones directas. Flutter solo mostrara las acciones disponibles para mejorar la experiencia.

## Flujos funcionales

### Registro, inicio de sesion y perfil

La pantalla inicial ofrecera estas opciones:

- **Iniciar sesion** con correo y contrasena.
- **Crear cuenta** con nombre visible, correo y contrasena.
- **He olvidado mi contrasena**, para recibir por correo el enlace de recuperacion de Supabase Auth.

La autenticacion y las sesiones se gestionaran con Supabase Auth. La aplicacion no guardara contrasenas en sus propias tablas. Tras iniciar sesion correctamente, llevara al usuario a **Mis ediciones**; si ya existe una sesion valida, abrira directamente esa pantalla. Tambien incluira una opcion para cerrar sesion.

El perfil tendra un nombre visible para los compañeros. Al crear la cuenta, ese nombre se guardara en el perfil asociado al usuario autenticado.

Si la sesion caduca durante una operacion, se explicara el motivo y se ofrecera volver a identificarse. Al cerrar sesion, se limpiaran del estado de la aplicacion los datos de la cuenta anterior.

### Ediciones del festival

Una edicion tendra:

- Nombre.
- Recinto.
- Fecha de inicio.
- Fecha de fin.
- Descripcion opcional.

La cuenta creadora sera automaticamente propietaria.

Mis ediciones mostrara las ediciones activas ordenadas por fecha de inicio y tendra una seccion separada para las archivadas.

Cada ficha dara acceso a agenda, gastos, documentos y miembros.

El propietario podra archivar y reactivar la edicion. En estado archivado no se permitiran escrituras. Cambiar las fechas no podra dejar actividades fuera del nuevo intervalo.

### Invitaciones y miembros

El propietario invitara indicando:

- Correo de la cuenta invitada.
- Rol editor o lector.

La aplicacion generara una invitacion de un solo uso con validez de siete dias y mostrara un codigo o enlace.

Al aceptar, la cuenta debera coincidir con el correo invitado. La incorporacion y la marcacion de la invitacion como utilizada deberan realizarse en una sola transaccion.

La aplicacion distinguira invitaciones pendientes, caducadas, revocadas y pertenecientes a otra cuenta.

Aceptarla dos veces desde dispositivos distintos debera devolver el mismo miembro sin duplicarlo.

### Agenda

La agenda se agrupara por dias y se ordenara por hora.

Las actividades podran representar:

- Pruebas de sonido.
- Talleres.
- Actuaciones.
- Montaje.
- Desmontaje.
- Reuniones.
- Otras tareas del festival.

Cada actividad tendra:

- Titulo.
- Fecha.
- Hora de inicio.
- Hora de fin opcional.
- Categoria.
- Ubicacion.
- Notas opcionales.

Las categorias iniciales seran pruebas de sonido, talleres, actuaciones, montaje, desmontaje y reuniones.

La fecha debera estar dentro del intervalo de la edicion. Si existe hora de fin, sera posterior a la hora de inicio.

Se implementara filtrado por categoria y un estado vacio para el dia seleccionado.

Los cambios se recibirán mediante Supabase Realtime y se actualizara la agenda al recuperar la conexion o volver a la pantalla.

### Gastos

Cada gasto tendra:

- Concepto.
- Importe positivo en euros.
- Fecha.
- Categoria.
- Persona que pago.
- Miembros incluidos en el reparto.
- Persona que registro el gasto.

Las categorias podran incluir alquiler de equipo, carteleria, decoracion, material de taller, proveedores y otras.

Se admitiran dos modalidades:

1. Reparto a partes iguales.
2. Reparto por importes personalizados.

El sistema guardara todos los importes en centimos. En el reparto a partes iguales, el resto se asignara de un centimo en uno siguiendo el orden de seleccion.

Por ejemplo, 10 EUR entre tres personas producen 3,34 EUR, 3,33 EUR y 3,33 EUR.

En el reparto personalizado, la suma debera coincidir exactamente con el total.

Gasto y repartos se crearán o actualizaran juntos. Si falla la validacion, no quedara ningun registro parcial.

La lista permitira filtrar por categoria y por persona que pago.

### Resumen de cuentas

El resumen mostrara:

- Gasto total registrado.
- Total pagado por miembro.
- Importe asignado a cada miembro.
- Saldo de cada miembro.

La formula sera:

`saldo = importe pagado - importe asignado`

Un saldo positivo indica que la persona debe recibir dinero. Un saldo negativo indica que debe aportar dinero.

La suma de todos los saldos debera ser exactamente cero.

Ejemplo del festival:

| Miembro | Ha pagado | Le corresponde | Saldo |
|---|---:|---:|---:|
| Editora | 150,00 EUR | 50,00 EUR | +100,00 EUR |
| Miembro 2 | 0,00 EUR | 50,00 EUR | -50,00 EUR |
| Miembro 3 | 0,00 EUR | 50,00 EUR | -50,00 EUR |
| Total | 150,00 EUR | 150,00 EUR | 0,00 EUR |

### Documentos privados

Los documentos podran ser planos, presupuestos, facturas y fotografias del montaje.

Solo se permitiran PDF, JPEG y PNG de hasta 10 MB.

Cada documento tendra:

- Titulo visible.
- Autor.
- Fecha de subida.
- Ruta privada.
- Tipo MIME.
- Tamano.

Los archivos se almacenaran en un bucket privado de Supabase Storage.

Solo podran abrirlos los miembros de la edicion. Los propietarios podran eliminar cualquier documento y los editores solo los que hayan creado.

Durante la subida se mostrara el progreso. Si falla, la interfaz permitira reintentar sin dejar metadatos visibles para un archivo inexistente.

## Modelo de datos

Tablas principales:

- `profiles`: perfil asociado a la cuenta.
- `festival_editions`: edicion del festival.
- `edition_members`: miembros y roles.
- `edition_invitations`: invitaciones, validez y uso.
- `activities`: actividades de la agenda.
- `expenses`: gastos registrados.
- `expense_splits`: reparto de cada gasto.
- `edition_documents`: metadatos de los documentos privados.

Restricciones principales:

- Un usuario solo podra aparecer una vez como miembro de la misma edicion.
- Un usuario solo aparecera una vez en el reparto de un gasto.
- El pagador debera pertenecer a la edicion.
- Los participantes del reparto deberan pertenecer a la edicion.
- La fecha de una actividad debera estar dentro de las fechas de la edicion.
- El importe del gasto debera ser positivo.
- El gasto y sus repartos se guardaran mediante transacciones o funciones SQL atomicas.
- Los documentos tendran una ruta privada asociada a su edicion.

## Seguridad y Supabase

Se aplicaran politicas RLS a las tablas expuestas.

Las funciones SQL deberan validar:

- Identidad de la cuenta que ejecuta la operacion.
- Rol dentro de la edicion.
- Estado activo o archivado.
- Pertenencia al festival.
- Datos enviados y fechas validas.

El almacenamiento usara politicas basadas en pertenencia al festival. Una cuenta ajena no podra conocer ni descargar rutas de documentos aunque conozca su URL.

Las migraciones versionaran tablas, restricciones, funciones y politicas.

Las claves con privilegios elevados no se incluiran en Flutter ni en el repositorio.

## Flutter

La aplicacion debera:

- Mantener separada la logica de reparto y calculo de saldos para poder probarla sin interfaz.
- Validar formularios y mostrar el error junto al campo correspondiente.
- Representar estados de carga, lista vacia, error y recuperacion.
- Evitar el envio multiple de invitaciones, gastos y documentos.
- Adaptarse a dos tamanos de pantalla y permitir usar el teclado en los formularios.
- Mostrar fechas e importes en formato español.
- Usar etiquetas como «Debe aportar», «Debe recibir» y «Al dia».

## Datos de demostracion

Se prepararan varias cuentas:

- Una cuenta propietaria.
- Una cuenta editora.
- Una cuenta lectora.
- Una cuenta ajena a la edicion.

Existira como minimo:

- Una edicion principal del festival compartida entre varias cuentas.
- Otra edicion privada.
- Una actividad compartida durante la demostracion.
- El alquiler de equipo de 150 EUR.
- Documentos privados de prueba.
- Invitaciones pendientes y utilizadas.

## Pruebas necesarias

Las pruebas deberan cubrir:

- Calculo de saldo.
- Suma exacta de todos los saldos.
- Reparto de 10 EUR entre tres personas.
- Rechazo de un reparto que no coincide con el total.
- Rechazo de una escritura realizada por un lector.
- Rechazo de acceso a un documento privado por una cuenta ajena.
- Rechazo de cambio de fechas que deje actividades fuera del intervalo.
- Ausencia de registros parciales cuando falle una transaccion.

## Escenario de demostracion

1. El propietario crea una edicion del festival.
2. Invita a una cuenta como editora.
3. La editora acepta la invitacion desde su sesion.
4. Cambia la prueba de sonido de las 16:00 a las 17:00.
5. La segunda sesion observa la actualizacion mediante Realtime.
6. Se registra un alquiler de 150 EUR pagado por la editora y repartido entre tres organizadores.
7. Se verifica que los saldos sean +100 EUR, -50 EUR y -50 EUR.
8. Un miembro legitimo abre un presupuesto privado.
9. Una cuenta ajena intenta abrir el mismo archivo y recibe un rechazo.
10. El propietario archiva la edicion y confirma que los miembros conservan acceso de lectura.

## Entrega

La entrega incluira:

- Repositorio Flutter.
- Migraciones SQL.
- README de instalacion.
- Esquema breve del modelo de datos.
- Datos de demostracion.
- Pruebas unitarias y de integracion.
- Configuracion para ejecutar Supabase y la aplicacion.
