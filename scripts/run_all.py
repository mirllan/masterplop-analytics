"""
Ejecuta todos los scripts SQL en orden sobre DuckDB (en memoria)
y exporta los resultados de cada indicador a outputs/ en CSV y JSON.

Uso (desde la raíz del repositorio):
    pip install duckdb
    python scripts/run_all.py
"""
import json
import os
import pathlib

import duckdb

ROOT = pathlib.Path(__file__).resolve().parents[1]
SQL_DIR = ROOT / "sql"
OUT_DIR = ROOT / "outputs"
OUT_DIR.mkdir(exist_ok=True)

con = duckdb.connect()

# 1. Ejecutar cada script en orden (00_, 01_, ...)
os.chdir(ROOT)  # las rutas de los .sql son relativas a la raíz
for sql_file in sorted(SQL_DIR.glob("*.sql")):
    print(f"-> {sql_file.name}")
    con.execute(sql_file.read_text(encoding="utf-8"))

# 2. Exportar las vistas finales
exports = {
    "kpi_volumen": "SELECT * FROM kpi_volumen ORDER BY trimestre, product_type",
    "kpi_volumen_producto": "SELECT * FROM kpi_volumen_producto ORDER BY trimestre, product_type, product_name",
    "kpi_ticket_trimestral": "SELECT * FROM kpi_ticket_trimestral ORDER BY trimestre",
    "tendencia_mensual": "SELECT * FROM tendencia_mensual ORDER BY anio, mes, product_type",
    "kpi_ticket_regional": "SELECT * FROM kpi_ticket_regional ORDER BY product_name",
    "kpi_ticket_regional_pais": "SELECT * FROM kpi_ticket_regional_pais ORDER BY pais, product_name",
    "kpi_top_mcg": "SELECT * FROM kpi_top_mcg ORDER BY ranking",
    "kpi_contactless": "SELECT * FROM kpi_contactless ORDER BY pct_gasto_contactless DESC",
    "cashback_resumen": "SELECT * FROM cashback_resumen",
    "cashback_distribucion": "SELECT rango_cashback_usd, tarjetas, costo_usd FROM cashback_distribucion ORDER BY orden",
    "cashback_sensibilidad": "SELECT escenario, tarjetas_impactadas, costo_con_tope_usd, costo_sin_tope_usd FROM cashback_sensibilidad ORDER BY orden",
    "cashback_por_producto": """
        SELECT product_name, COUNT(*) FILTER (WHERE cashback_usd > 0) AS tarjetas_impactadas,
               SUM(cashback_usd) AS costo_usd
        FROM cashback_por_tarjeta GROUP BY 1 ORDER BY 1""",
    "resumen_general": """
        SELECT COUNT(*) AS transacciones, COUNT(DISTINCT card_id) AS tarjetas,
               SUM(amt) AS gasto_neto_usd, COUNT(DISTINCT ctry_card) AS paises,
               MIN(prch_date) AS desde, MAX(prch_date) AS hasta
        FROM stg_transacciones""",
}

bundle = {}
for name, query in exports.items():
    df = con.execute(query).df()
    df.to_csv(OUT_DIR / f"{name}.csv", index=False)
    bundle[name] = json.loads(df.to_json(orient="records", date_format="iso"))
    print(f"   {name}: {len(df)} filas")

(OUT_DIR / "resultados.json").write_text(
    json.dumps(bundle, ensure_ascii=False, indent=2), encoding="utf-8"
)
print("Listo: resultados en outputs/")
