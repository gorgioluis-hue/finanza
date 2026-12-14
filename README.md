# Mis Finanzas (app Flutter)

App personal de finanzas: salario, cuánto te sobra cada mes, otros ingresos no fijos,
gastos por categoría, préstamos con cuotas, tarjetas de crédito y ahorros. Moneda en
Guaraníes (Gs) sin decimales. Clave de acceso con bloqueo por inactividad. Todos los
datos se guardan solo en el teléfono.

## Cómo obtener el APK GRATIS (sin instalar nada en tu PC)

Usamos GitHub Actions: subís este código a GitHub y un robot compila el APK por vos.

1. Creá una cuenta gratis en https://github.com (si no tenés).
2. Creá un repositorio nuevo (botón **New**), por ejemplo `mis-finanzas`. Dejalo **Public**.
3. Subí TODOS los archivos de esta carpeta al repositorio:
   - Opción fácil: en la página del repo, **Add file → Upload files**, y arrastrá
     la carpeta completa (incluida la carpeta oculta `.github`). Confirmá con **Commit**.
4. Al subir, la compilación arranca sola. Entrá a la pestaña **Actions** del repo.
   (Si no arranca, entrá a Actions → "Compilar APK" → **Run workflow**.)
5. Esperá ~10 minutos a que termine (tilde verde ✓).
6. Abrí esa ejecución y abajo, en **Artifacts**, descargá **MisFinanzas-APK**.
   Es un .zip: adentro está `app-release.apk`.

## Instalar el APK en tu Android

1. Pasá el `app-release.apk` a tu teléfono (WhatsApp, correo, cable o Google Drive).
2. Tocalo para instalar. Android te pedirá permitir "Instalar apps desconocidas"
   para ese navegador/app: aceptá.
3. Listo: queda como una app normal, con su ícono, en tu lista de apps.

## Notas
- La primera vez entrá a Ajustes y revisá tu salario; poné una clave si querés.
- Para respaldar: Ajustes → "Copiar copia de seguridad" (se copia el texto; pegalo en
  una nota). Para restaurar: Ajustes → "Restaurar copia".
- El ícono es el de Flutter por defecto; se puede personalizar después.
