"""
Genera dashboard/index.html a partir de dashboard/template.html,
inyectando los resultados de outputs/resultados.json y el logo en base64,
para que el tablero sea un único archivo autocontenido (publicable en
GitHub Pages sin servidor).

Uso (después de scripts/run_all.py):
    python scripts/build_dashboard.py
"""
import base64
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
template = (ROOT / "dashboard" / "template.html").read_text(encoding="utf-8")
data = (ROOT / "outputs" / "resultados.json").read_text(encoding="utf-8")
logo = base64.b64encode((ROOT / "dashboard" / "assets" / "masterplop_logo.png").read_bytes()).decode()

html = template.replace("/*__DATA__*/", data).replace("__LOGO__", "data:image/png;base64," + logo)
(ROOT / "dashboard" / "index.html").write_text(html, encoding="utf-8")
print("dashboard/index.html generado")
