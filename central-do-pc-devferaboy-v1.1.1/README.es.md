# Central do Pc

**DevFeraBoy < / >**

[Português](README.md) • [English](README.en.md) • [Español](README.es.md) • [Français](README.fr.md)

**Versión 1.1.1** — mantenimiento local para Windows 10 y Windows 11, en rojo, negro y blanco, con el logotipo DevFeraBoy.

Central reúne mantenimiento guiado, diagnóstico, limpieza, reparación y herramientas extra en un panel local. No promete milagros ni desactiva protecciones de Windows: primero mide y muestra el problema; después pide confirmación en las acciones que cambian el sistema.

## Idiomas

Usa el selector de idiomas en la parte superior del panel:

- **BR — Português**
- **US — English**
- **ES — Español**
- **FR — Français**

La elección queda guardada en el navegador y acompaña el panel, las herramientas ejecutadas desde Central, preguntas, confirmaciones, informes y encabezados CSV generados por ella. Si cambias el idioma con una herramienta en ejecución, la consola ya mostrada se traduce y los próximos pasos también siguen la nueva elección. Los scripts descargados desde el panel ya salen con el idioma elegido como predeterminado.

> Los mensajes generados por el propio Windows — como partes de la salida de DISM, SFC, chkdsk y excepciones del sistema — pueden seguir en el idioma instalado en Windows.

## Cómo abrir

1. Extrae el ZIP en una carpeta normal, como Documentos o Escritorio.
2. Abre `Iniciar-Central.bat`.
3. Acepta el permiso de administrador.
4. El panel se abre en el navegador en `http://127.0.0.1:8787/`.
5. Mantén abierta la ventana de Central mientras usas el panel.

Si el puerto 8787 está ocupado, Central prueba automáticamente los siguientes puertos y muestra la dirección usada.

Para crear un acceso directo con el logotipo en el Escritorio, abre `Criar-Atalho.bat`.

## Herramientas

### Mantenimiento guiado

Guía el mantenimiento en secuencia y pide confirmación antes de cada etapa importante:

1. Punto de restauración opcional.
2. Comprobación rápida de sistema, memoria, disco y reinicio pendiente.
3. Diagnóstico completo opcional.
4. Limpieza segura opcional.
5. Comprobación de red y seguridad.
6. Reparación de integridad opcional con DISM/SFC.
7. Resumen final en HTML y registro en la carpeta `Documentos\DevFeraBoy\Central-do-Pc`.

### Diagnóstico completo

- Mide CPU, memoria, disco y frecuencia en tiempo real.
- Muestra los procesos más pesados.
- Comprueba espacio, SMART, temperatura cuando está disponible, inicio, eventos y Defender.
- Genera nota de salud e informe HTML en la carpeta `Documentos\DevFeraBoy\Central-do-Pc`.

### Limpieza segura

- Analiza temporales, cachés de navegadores, caché de GPU, miniaturas, informes de error, volcados, Papelera, carpetas vacías y duplicados.
- Muestra un informe antes de borrar.
- Pregunta categoría por categoría.
- Los duplicados pueden ir a una cuarentena reversible en `_Duplicados_Quarentena`, en la raíz del disco.
- Genera informe HTML, CSV de duplicados y registro de acciones.

> Revisa el informe de duplicados antes de borrar. Carpetas de juegos, programas y proyectos pueden tener archivos iguales a propósito.

### Reparador de Windows

- Crea un punto de restauración cuando es posible.
- Ejecuta DISM y SFC.
- Restablece la caché de Windows Update manteniendo carpetas `.bak` para revisión.
- Vuelve a registrar la app Seguridad de Windows.
- Permite reparar con una ISO de la misma versión/edición/idioma.
- Comprueba la unidad del sistema con `chkdsk /scan`.
- Guarda un registro completo en la carpeta `Documentos\DevFeraBoy\Central-do-Pc`.

DISM y SFC pueden tardar muchos minutos. No apagues el PC durante la reparación.

### Red e Internet

- Lista adaptadores, IP, puerta de enlace, DNS e información básica de Wi-Fi.
- Prueba puerta de enlace, internet, DNS y HTTPS.
- Explica si el problema parece estar en el PC, router, proveedor, DNS o HTTPS.
- Permite limpiar DNS, renovar IP y, solo con confirmación reforzada, restablecer Winsock/TCP-IP.

### Seguridad

- Muestra antivirus registrados y estado de Microsoft Defender.
- Comprueba firewall, UAC, Secure Boot, TPM y BitLocker cuando están disponibles.
- Avisa sobre reinicio pendiente y exceso de administradores locales.
- Actualiza firmas y ejecuta análisis rápido o completo de Defender.

Central no desactiva antivirus, firewall ni otras protecciones.

### Anti-PUP con cuarentena reversible

- Busca patrones conocidos de adware, programas potencialmente no deseados (PUP) y secuestro del navegador.
- Verifica programas instalados, inicio, tareas programadas, servicios, extensiones y configuración de Chrome, Edge, Brave, Opera y Firefox, accesos directos del navegador, archivo hosts, proxy y DNS.
- Clasifica los hallazgos en **Eliminación recomendada** (patrón conocido), **Verificar con atención** (heurística, puede ser legítimo) e **Información** (contexto).
- Genera informe HTML y CSV en la carpeta `Documentos\DevFeraBoy\Central-do-Pc`. Se ejecuta sin red y sin administrador obligatorio (sin administrador, algunas áreas pueden no estar disponibles para lectura).

> La verificación en sí solo lee e informa. Después, los elementos de **Eliminación recomendada** pueden ir a una **cuarentena reversible**: nada se borra permanentemente — archivos/accesos/extensiones se mueven, tareas y servicios se desactivan con el estado original registrado, valores del Registro/hosts/proxy salen con copia de seguridad y antes se intenta un punto de restauración. Para deshacer, abre `anti-pup/Restaurar-Quarentena.bat`. La restauración elevada lee solo la cuarentena del sistema (carpeta solo para administradores) y valida cada elemento del manifiesto antes de actuar; sin elevación, lee solo la cuarentena de tu usuario. Los elementos **Verificar con atención** nunca se eliminan automáticamente, y un programa instalado conocido se desinstala manualmente en Configuración > Aplicaciones. No es un antivirus y no garantiza que el PC esté limpio: la lista inicial de patrones es menor que la de un producto comercial. Para uso separado, abre `anti-pup/Iniciar-AntiPUP.bat`.

### Inicio y rendimiento

- Lista programas que inician con Windows.
- Muestra servicios automáticos de terceros, tareas de arranque/inicio de sesión, plan de energía y procesos que usan más memoria.
- Exporta la lista de inicio en CSV.
- Abre la pantalla oficial de aplicaciones de inicio para desactivar solo lo que reconozcas.

### Copia de seguridad e inventario

- Muestra puntos de restauración y espacio libre.
- Crea un punto de restauración manual.
- Exporta inventario HTML y CSV de programas, inicio, controladores y dispositivos con error.
- Exporta controladores instalados a la carpeta `Documentos\DevFeraBoy\Central-do-Pc`, con aviso de tamaño.
- Abre la configuración de copia de seguridad y Restaurar sistema.

Usa el inventario antes de formatear, cambiar SSD, tocar controladores o hacer una reparación grande.

## Orden recomendado

1. **Mantenimiento guiado** para el paso a paso completo.
2. **Diagnóstico** para descubrir el cuello de botella.
3. **Limpieza** si hay poco espacio o muchos temporales/duplicados.
4. **Copia de seguridad e inventario** antes de reparaciones mayores.
5. **Reparador** si hay error de Windows Update o archivos del sistema.
6. **Red, Seguridad, Anti-PUP e Inicio** según el síntoma.

Reinicia el PC antes de empezar si hay una actualización o reparación pendiente.

## Privacidad y seguridad

- El panel escucha solo en `127.0.0.1`, es decir, en este equipo.
- El panel se abre con una clave de un solo uso cambiada por una cookie de sesión `HttpOnly`; las acciones usan un token temporal generado en cada apertura.
- Solo se ejecuta una herramienta por vez.
- Informes y registros se guardan localmente, en la carpeta `Documentos\DevFeraBoy\Central-do-Pc` (creada automáticamente).
- Central no envía tus archivos ni informes a internet.
- Algunas pruebas de red acceden a `1.1.1.1` y `www.microsoft.com` solo para confirmar conectividad, DNS y HTTPS.

Los informes pueden contener nombres de programas, rutas de archivos, hardware y configuración de red. Revísalos antes de compartirlos.

## Archivos generados

Los nombres empiezan con `Central-do-Pc-`, por ejemplo:

- `Central-do-Pc-Manutencao-Guiada-AAAAMMDD-HHMM.html`
- `Central-do-Pc-Diagnostico-AAAAMMDD-HHMM.html`
- `Central-do-Pc-AntiPUP-AAAAMMDD-HHMM.html`
- `Central-do-Pc-AntiPUP-AAAAMMDD-HHMM.csv`
- `Central-do-Pc-Limpeza-AAAAMMDD-HHMM.html`
- `Central-do-Pc-Reparo-AAAAMMDD-HHMM.log`
- `Central-do-Pc-Rede-AAAAMMDD-HHMM.log`
- `Central-do-Pc-Inventario-AAAAMMDD-HHMM/inventario.html`

## Estructura

```text
Central-do-Pc/
├── Iniciar-Central.bat
├── Central-PC.ps1
├── Central-PC.html
├── Criar-Atalho.bat
├── Criar-Atalho.ps1
├── README.md
├── README.en.md
├── README.es.md
├── README.fr.md
├── assets/
├── diagnostico/
├── limpeza/
├── reparo-do-pc/
├── anti-pup/
└── ferramentas/
    ├── Ferramentas-PC.ps1
    └── Manutencao-Guiada.ps1
```

Cada carpeta de herramienta también tiene un archivo `Iniciar-*.bat` para uso separado.

## Problemas comunes

### Windows pidió permiso de administrador

Es esperado. Diagnóstico completo, limpieza de áreas del sistema, reparación, exportación de controladores y algunas comprobaciones necesitan ese permiso.

### El panel se abrió, pero los botones están desactivados

Ábrelo con `Iniciar-Central.bat`, no directamente con `Central-PC.html`. Mantén abierta la ventana de Central.

### El puerto estaba ocupado

Central prueba otro puerto automáticamente. Usa la dirección mostrada en su ventana.

### El antivirus o SmartScreen avisó sobre el script

Los scripts PowerShell descargados de internet pueden generar aviso. Comprueba que el ZIP vino de la fuente esperada, extrae la carpeta completa y no ejecutes archivos `.ps1` sueltos de origen desconocido.

### Una herramienta tardó mucho

El diagnóstico mide durante 30 segundos; en el mantenimiento guiado, unos 15 segundos. La limpieza puede tardar en discos grandes. DISM, SFC y el análisis completo de Defender pueden tardar bastante. Usa **Detener** solo si realmente necesitas interrumpir.

## Versión 1.1.1

- Informes, registros, inventario, controladores, CSV y el resumen final ahora se guardan juntos en la carpeta `Documentos\DevFeraBoy\Central-do-Pc`, creada automáticamente — nada queda disperso en el Escritorio. El acceso directo sigue en el Escritorio.
- Guía paso a paso actualizada a la v1.1.1, con la nueva carpeta de informes.

## Versión 1.1.0

- Nuevo módulo **Anti-PUP** en la categoría Seguridad: verificación de adware, programas potencialmente no deseados (PUP) y secuestro del navegador — programas instalados, inicio, tareas, servicios, navegadores/extensiones, accesos directos, hosts, proxy y DNS — con informe HTML y CSV, en PT/EN/ES/FR, sin red.
- **Cuarentena reversible** para elementos de patrón conocido: nada se borra permanentemente, todo tiene copia y manifiesto, restaurable con `anti-pup/Restaurar-Quarentena.bat`. Los elementos heurísticos nunca se eliminan automáticamente.
- Seguridad del panel reforzada: clave de apertura de un solo uso cambiada por cookie de sesión `HttpOnly` + `SameSite=Strict`, CSP con nonce y validación de origen.
- Correcciones: la Limpieza ya no descarta carpetas con la misma longitud de ruta; los lanzadores `.bat` funcionan en carpetas con apóstrofo en el nombre; el restablecimiento de Windows Update vuelve a encender solo los servicios que estaban encendidos.
- Límite honesto: Anti-PUP no es un antivirus y la lista inicial de patrones es menor que la de un producto comercial.

## Versión 1.0.1

- Corrección: cambiar el idioma durante una herramienta en ejecución ahora traduce la consola ya mostrada y aplica la nueva elección a los próximos pasos e informes.
- Corrección: los mensajes conocidos de Windows (punto de restauración, DISM, SFC y chkdsk) siguen el idioma elegido, sin traducir rutas ni claves del Registro.
- Corrección: los botones S/N/1/ENTER solo envían cuando hay una pregunta esperando respuesta, muestran la respuesta en la consola y avisan cuando la herramienta sigue trabajando.

- Panel local en rojo, negro y blanco, con **Central do Pc** y **DevFeraBoy < / >** debajo del nombre.
- Selector de idiomas PT/EN/ES/FR en la parte superior del panel.
- Mantenimiento guiado con confirmaciones y resumen final.
- Diagnóstico, limpieza, reparación, red, seguridad, inicio y copia de seguridad/inventario.
- Menú fijo, modo claro/oscuro, botón volver arriba, animaciones suaves y diseño adaptable.
- Estado verde cuando está conectada y rojo cuando está desconectada.
- Informes y registros locales con la identidad DevFeraBoy.
