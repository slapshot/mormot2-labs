"""Static source inspection helper, not a Pascal parser."""
import re
from pathlib import Path

def uses_of(path: Path) -> set[str]:
    """Estrae gli import `uses` da unit semplici (non un parser Pascal completo)."""
    source = path.read_text(encoding="utf-8")
    # Le nostre unit usano commenti // e direttive {$...}, non generazione
    # di import condizionati. Ignoriamo tali commenti per non avere falsi match.
    source = re.sub(r"//[^\n]*", "", source)
    source = re.sub(r"\{\$[^}]*\}", "", source)
    found: set[str] = set()
    for match in re.finditer(r"(?im)^\s*uses\s+([^;]+);", source):
        for name in match.group(1).split(","):
            name = name.strip().lower()
            if name:
                found.add(name)
    return found
