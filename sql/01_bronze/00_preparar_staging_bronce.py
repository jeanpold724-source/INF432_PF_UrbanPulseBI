"""
00_preparar_staging_bronce.py
Convierte las fuentes crudas de data/raw/ (Parquet y JSON) en archivos CSV planos
sin aplicar limpieza, filtros ni transformaciones de negocio, dejándolos listos
para su ingesta masiva (BULK INSERT) mediante el procedimiento bronze.load_bronze.

Uso:
    python sql/01_bronze/00_preparar_staging_bronce.py
"""
from pathlib import Path
import json
import pandas as pd

REPO_ROOT = Path(__file__).resolve().parents[2]
RAW_DIR = REPO_ROOT / "data" / "raw"
STAGING_DIR = REPO_ROOT / "data" / "staging_bronze"
STAGING_DIR.mkdir(parents=True, exist_ok=True)

TRIP_COLUMNS_ORDER = [
    "VendorID",
    "lpep_pickup_datetime",
    "lpep_dropoff_datetime",
    "store_and_fwd_flag",
    "RatecodeID",
    "PULocationID",
    "DOLocationID",
    "passenger_count",
    "trip_distance",
    "fare_amount",
    "extra",
    "mta_tax",
    "tip_amount",
    "tolls_amount",
    "ehail_fee",
    "improvement_surcharge",
    "total_amount",
    "payment_type",
    "trip_type",
    "congestion_surcharge",
    "cbd_congestion_fee",
]
INT_COLS = [
    "VendorID",
    "RatecodeID",
    "PULocationID",
    "DOLocationID",
    "passenger_count",
    "payment_type",
    "trip_type",
]


def export_trips_csv() -> int:
    out_csv = STAGING_DIR / "tlc_green_trips_raw.csv"
    if out_csv.exists():
        out_csv.unlink()

    parquet_files = sorted((RAW_DIR / "trips").glob("green_tripdata_*.parquet"))
    if not parquet_files:
        raise FileNotFoundError(f"No se encontraron archivos Parquet en {RAW_DIR / 'trips'}")

    total_rows = 0
    first_write = True
    for pf in parquet_files:
        df = pd.read_parquet(pf)
        for col in TRIP_COLUMNS_ORDER:
            if col not in df.columns:
                df[col] = pd.NA
        df = df[TRIP_COLUMNS_ORDER].copy()

        for col in INT_COLS:
            df[col] = pd.to_numeric(df[col], errors="coerce").astype("Int64")

        for dt_col in ("lpep_pickup_datetime", "lpep_dropoff_datetime"):
            df[dt_col] = pd.to_datetime(df[dt_col], errors="coerce").dt.strftime("%Y-%m-%d %H:%M:%S")

        df.to_csv(
            out_csv,
            mode="w" if first_write else "a",
            header=first_write,
            index=False,
            encoding="utf-8",
        )
        first_write = False
        total_rows += len(df)
    print(f"[OK] Trips exportados 1:1 a CSV: {total_rows:,} filas -> {out_csv.name}")
    return total_rows


def export_population_csv() -> int:
    src = RAW_DIR / "catalogs" / "nyc_population_borough.json"
    out_csv = STAGING_DIR / "dcp_nyc_population_raw.csv"
    data = json.loads(src.read_text(encoding="utf-8"))
    df = pd.DataFrame(data)
    df.to_csv(out_csv, index=False, encoding="utf-8")
    print(f"[OK] Población DCP exportada 1:1: {len(df)} filas -> {out_csv.name}")
    return len(df)


def export_weather_csv() -> int:
    src = RAW_DIR / "weather" / "nyc_weather_2021_2025.json"
    out_csv = STAGING_DIR / "openmeteo_nyc_weather_raw.csv"
    data = json.loads(src.read_text(encoding="utf-8"))
    df = pd.DataFrame(data["daily"])
    df.to_csv(out_csv, index=False, encoding="utf-8")
    print(f"[OK] Clima Open-Meteo exportado 1:1: {len(df)} filas -> {out_csv.name}")
    return len(df)


def export_holidays_csv() -> int:
    src = RAW_DIR / "holidays" / "us_holidays_2021_2025.json"
    out_csv = STAGING_DIR / "nager_us_holidays_raw.csv"
    data = json.loads(src.read_text(encoding="utf-8-sig"))
    rows = []
    for item in data:
        counties = item.get("counties")
        types = item.get("types")
        rows.append(
            {
                "date": item.get("date"),
                "localName": item.get("localName"),
                "name": item.get("name"),
                "countryCode": item.get("countryCode"),
                "fixed": item.get("fixed"),
                "global": item.get("global"),
                "counties": ",".join(counties) if isinstance(counties, list) else "",
                "launchYear": item.get("launchYear") if item.get("launchYear") is not None else "",
                "types": ",".join(types) if isinstance(types, list) else "",
            }
        )
    df = pd.DataFrame(rows)
    df.to_csv(out_csv, index=False, encoding="utf-8")
    print(f"[OK] Feriados Nager.Date exportados 1:1: {len(df)} filas -> {out_csv.name}")
    return len(df)


if __name__ == "__main__":
    export_trips_csv()
    export_population_csv()
    export_weather_csv()
    export_holidays_csv()
    print(">> Staging CSV crudo listo para bronze.load_bronze.")
