/// Press Start 2P cubre ASCII, Latin-1 en minúscula (á, ñ, ¡, ×, ½, ·, »)
/// pero no emojis, `✦ ⚔ ⏱ ⏳ ✔ ✘ ₵ 🛡`, ni dibuja bien las MAYÚSCULAS
/// acentuadas ("MISIóN"). Esto los cambia por equivalentes que la fuente
/// sí tiene. Los símbolos que son íconos (`★ → ← ♥ ♦ ▶ ▲ ▼ ◀ ▾`, y `✦`
/// que pasa a `♦`) NO son texto: `ProtoText` / `symbolSpans` los dibujan
/// como sprite propio (`kSymbolIcons`, ui-reform parte 8) y `₵` es la
/// moneda `icono_oro`. Ver docs/specs/ui_style.md § "Texto y la fuente".
String retroText(String s) => s
    .replaceAll('−', '-')
    .replaceAll('▸', '>')
    .replaceAll('₵', '\$')
    .replaceAll('✦', '♦')
    .replaceAll(' ⏳', ' (retrasa)')
    .replaceAll('⏳ ', '')
    .replaceAll('⏳', '')
    .replaceAll('✔', 'ok')
    .replaceAll('✘', 'x')
    .replaceAll('⚔ ', '')
    .replaceAll('⏱ ', '')
    .replaceAll('🛡', '')
    .replaceAll('ⓘ', '')
    .replaceAll('Á', 'A')
    .replaceAll('É', 'E')
    .replaceAll('Í', 'I')
    .replaceAll('Ó', 'O')
    .replaceAll('Ú', 'U');
