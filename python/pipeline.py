"""Orquestacion del pipeline ELT de FinTrust en BigQuery."""

import argparse
import os
import sys
from pathlib import Path

from dotenv import load_dotenv
from google.api_core.exceptions import GoogleAPIError
from google.cloud import bigquery


PROJECT_ROOT = Path(__file__).resolve().parents[1]
ENV_PATH = PROJECT_ROOT / ".env"

# Pasos de inicializacion. Deben ejecutarse una sola vez sobre un entorno vacio.
SETUP_STEPS = [
    "sql/00-setup/create_schemas.sql",
    "sql/01-raw/create_raw_tables.sql",
    "sql/01-raw/load_sample_data.sql",
    "sql/02-staging/create_staging_tables.sql",
]

# Pasos regulares del ELT. Se pueden ejecutar de forma recurrente.
ELT_STEPS = [
    "sql/02-staging/stg_customers.sql",
    "sql/02-staging/stg_loans.sql",
    "sql/02-staging/stg_installments.sql",
    "sql/02-staging/stg_payments.sql",
    "sql/03-analytics/dq_table_relationships_detail.sql",
    "sql/04-business-queries/q01_daily_disbursement.sql",
    "sql/04-business-queries/q02_daily_collection.sql",
    "sql/04-business-queries/q03_portfolio_by_cohort.sql",
    "sql/04-business-queries/q04_top_overdue_credits.sql",
    "sql/05-bi/bi_fintrust_dashboard.sql",
]


class PipelineStepError(RuntimeError):
    """Error controlado para detener el pipeline e identificar el paso fallido."""


class FintrustPipeline:
    """Ejecuta scripts SQL del proyecto en BigQuery en orden controlado."""

    def __init__(self):
        """Carga configuracion local y crea el cliente de BigQuery."""
        load_dotenv(ENV_PATH)

        self.project_id = os.getenv("GCP_PROJECT_ID")
        self.location = os.getenv("BQ_LOCATION", "US")

        if not self.project_id:
            raise ValueError("Falta configurar GCP_PROJECT_ID en el archivo .env")

        self.client = bigquery.Client(
            project=self.project_id,
            location=self.location,
        )

        print(f"Conectado al proyecto: {self.client.project}")
        print(f"Ubicacion BigQuery: {self.location}")

    def run_sql_file(self, relative_path):
        """Lee, valida y ejecuta un archivo SQL del proyecto en BigQuery.

        Si BigQuery rechaza la consulta, el error se captura y se relanza como
        PipelineStepError para cortar la ejecucion en el paso correcto.
        """
        file_path = PROJECT_ROOT / relative_path

        if not file_path.exists():
            raise FileNotFoundError(f"No existe el archivo SQL: {file_path}")

        query = file_path.read_text(encoding="utf-8").strip()

        if not query:
            print(f"Omitido archivo vacio: {relative_path}")
            return

        print(f"Ejecutando: {relative_path}")

        try:
            query_job = self.client.query(query)
            query_job.result()
        except GoogleAPIError as exc:
            # Errores esperados de BigQuery: permisos, sintaxis, billing, cuotas, etc.
            self._print_bigquery_error(relative_path, exc)
            raise PipelineStepError(f"Fallo el SQL: {relative_path}") from exc
        except Exception as exc:
            # Cubre fallos no esperados del entorno local o del cliente Python.
            print(f"Error inesperado en {relative_path}: {exc}")
            raise PipelineStepError(f"Fallo el SQL: {relative_path}") from exc

        print(f"Completado: {relative_path}")

    @staticmethod
    def _print_bigquery_error(relative_path, exc):
        """Imprime detalles utiles cuando BigQuery rechaza una consulta.

        BigQuery suele devolver reason, message y location. Estos campos ayudan
        a ubicar rapido si el problema esta en SQL, permisos, billing o datos.
        """
        print(f"Error de BigQuery en {relative_path}: {exc}")

        errors = getattr(exc, "errors", None)
        if not errors:
            return

        for index, error in enumerate(errors, start=1):
            reason = error.get("reason", "sin_reason")
            message = error.get("message", "sin_mensaje")
            location = error.get("location")

            if location:
                print(f"  {index}. [{reason}] {location}: {message}")
            else:
                print(f"  {index}. [{reason}] {message}")

    def execute_steps(self, steps):
        """Ejecuta una lista de scripts SQL en secuencia.

        La ejecucion es intencionalmente secuencial porque cada capa depende de
        la anterior: raw, staging, analytics, consultas de negocio y BI.
        """
        for step in steps:
            self.run_sql_file(step)

    def setup(self):
        """Ejecuta el setup inicial del entorno BigQuery.

        Incluye carga de datos de muestra. Por eso se recomienda correrlo una
        sola vez para evitar duplicar los INSERT de la capa raw.
        """
        self.execute_steps(SETUP_STEPS)
        print("Setup inicial finalizado correctamente.")

    def run_elt(self):
        """Ejecuta el flujo regular desde raw hasta la tabla final de BI."""
        self.execute_steps(ELT_STEPS)
        print("Pipeline ELT finalizado correctamente.")


def parse_args():
    """Define argumentos de linea de comandos para separar setup y ELT diario."""
    parser = argparse.ArgumentParser(
        description="Orquestador ELT de FinTrust para BigQuery."
    )
    parser.add_argument(
        "--setup",
        action="store_true",
        help="Ejecuta una sola vez la creacion inicial de raw, staging y analytics.",
    )
    return parser.parse_args()


def main():
    """Punto de entrada del pipeline.

    Retorna 0 si el flujo termina bien y 1 si algun paso falla. Esto permite
    integrarlo mas adelante con schedulers, CI/CD o alertas operativas.
    """
    args = parse_args()

    try:
        pipeline = FintrustPipeline()

        if args.setup:
            pipeline.setup()
        else:
            pipeline.run_elt()
    except Exception as exc:
        print(f"Pipeline fallido: {exc}")
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
