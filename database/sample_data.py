from sqlalchemy import Connection

from beta_plan import load_plan
from postgres import postgres_engine


def load_sample_data(connection: Connection) -> None:
    for name, sql in load_plan().items():
        if name != "schema.sql":
            connection.exec_driver_sql(sql)
    connection.exec_driver_sql("UPDATE plants SET review_status = 'demo'")


def main() -> None:
    with postgres_engine().begin() as connection:
        if connection.exec_driver_sql("SELECT EXISTS (SELECT 1 FROM plants)").scalar_one():
            print("Plants already exist. Sample data not loaded.")
            return
        load_sample_data(connection)
    print("Sample plants loaded.")


if __name__ == "__main__":
    main()
