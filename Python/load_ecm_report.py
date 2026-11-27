#!/QOpenSys/pkgs/bin/python3
"""Load ECM workbook data into existing IBM i DB2 tables."""

import subprocess
import sys
from datetime import date, datetime

from openpyxl import load_workbook

EXCEL_FILE = '/home/jflanary/ECM_DailyReport_20261008.xlsx'
OUTPUT_SQL = '/tmp/load_ecm.sql'
DB_LIBRARY = 'JAMIEDEV'

TABS = [
    {'sheet': 'Pending Orders', 'table': 'ECMPENDORD'},
    {'sheet': 'Booked Shipments', 'table': 'ECMBOOKSHP'},
]


def log(message):
    print(f"[{datetime.now().strftime('%H:%M:%S')}] {message}")


def sql_identifier(value, index, used):
    """Create a valid, unique DB2 column identifier from an Excel header."""
    name = ''.join(
        character if character.isalnum() or character == '_' else '_'
        for character in str(value or '').strip().upper()
    ).strip('_')
    if not name:
        name = f'COLUMN_{index + 1}'
    if name[0].isdigit():
        name = f'COL_{name}'

    base = name[:128]
    name = base
    suffix = 1
    while name in used:
        suffix += 1
        suffix_text = f'_{suffix}'
        name = f'{base[:128 - len(suffix_text)]}{suffix_text}'
    used.add(name)
    return name


def column_lengths(data_rows, column_count):
    """Return bounded VARCHAR lengths that fit a DB2 for i row."""
    lengths = []
    for index in range(column_count):
        observed = max(
            (len(str(row[index])) for row in data_rows
             if index < len(row) and row[index] is not None),
            default=1,
        )
        lengths.append(min(max(observed + 10, 32), 512))

    # Keep the total declared row size below DB2 for i's row-size limit.
    max_row_size = 30000
    while sum(lengths) > max_row_size:
        largest = max(range(len(lengths)), key=lengths.__getitem__)
        if lengths[largest] <= 32:
            break
        lengths[largest] = max(32, lengths[largest] // 2)
    return lengths


def sql_value(cell):
    """Convert an Excel value to a DB2 for i SQL literal."""
    if cell is None:
        return "''"
    if isinstance(cell, datetime):
        value = cell.strftime('%Y-%m-%d-%H.%M.%S')
        return f"TIMESTAMP('{value}')"
    if isinstance(cell, date):
        return f"DATE('{cell.strftime('%Y-%m-%d')}')"
    if isinstance(cell, bool):
        return '1' if cell else '0'
    if isinstance(cell, (int, float)):
        return str(cell)
    return "'{}'".format(str(cell).replace("'", "''"))


def run_ibmi_command(command, required=True):
    """Run an IBM i command through the PASE system utility."""
    log(f'Executing IBM i command: {command}')
    result = subprocess.run(
        ['/QOpenSys/usr/bin/system', command],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        universal_newlines=True,
    )
    if result.stdout:
        print(result.stdout.rstrip())
    if required and result.returncode != 0:
        raise RuntimeError(
            f'IBM i command failed with return code {result.returncode}: {command}'
        )
    return result.returncode


def table_exists(table_name):
    """Check whether an IBM i table/file already exists."""
    library, table = table_name.split('.', 1)
    return run_ibmi_command(
        f'CHKOBJ OBJ({library}/{table}) OBJTYPE(*FILE)',
        required=False,
    ) == 0


def run_sql_script():
    """Execute the generated SQL using the native IBM i RUNSQLSTM command."""
    command = (
        f"RUNSQLSTM SRCSTMF('{OUTPUT_SQL}') "
        'COMMIT(*NONE) NAMING(*SQL)'
    )
    run_ibmi_command(command)


def main():
    log('Starting ECM Daily Report Load')
    log(f'Reading Excel: {EXCEL_FILE}')

    workbook = None
    try:
        workbook = load_workbook(
            filename=EXCEL_FILE, read_only=True, data_only=True
        )
        available_sheets = workbook.sheetnames
        log(f'Available sheets in Excel: {available_sheets}')

        with open(OUTPUT_SQL, 'w', encoding='utf-8') as sql_file:
            sql_file.write('-- ================================================================\n')
            sql_file.write(f'-- Generated on {datetime.now()}\n')
            sql_file.write('-- ECM Daily Report - Pending Orders and Booked Shipments\n')
            sql_file.write('-- ================================================================\n\n')
            sql_file.write('SET SCHEMA JAMIEDEV;\n\n')

            for tab in TABS:
                process_sheet(workbook, tab, sql_file)
    except Exception as error:
        log(f'Cannot generate SQL: {error}')
        return 1
    finally:
        if workbook is not None:
            workbook.close()

    log(f'SQL script generated: {OUTPUT_SQL}')
    try:
        run_sql_script()
    except Exception as error:
        log(f'Database load failed: {error}')
        log(f'The generated SQL is available at {OUTPUT_SQL}')
        return 1

    log('Database load completed successfully.')
    log('Done.')
    return 0


def process_sheet(workbook, tab, sql_file):
    sheet_name = tab['sheet']
    table_name = f"{DB_LIBRARY}.{tab['table']}"

    try:
        if sheet_name not in workbook.sheetnames:
            raise KeyError(
                f"Worksheet '{sheet_name}' does not exist. "
                f'Available: {workbook.sheetnames}'
            )

        rows = list(workbook[sheet_name].iter_rows(values_only=True))
        if not rows:
            log(f'Sheet {sheet_name} is empty')
            sql_file.write(f'-- WARNING: Sheet {sheet_name} is empty\n\n')
            return

        used_headers = {'LOAD_SOURCE', 'LOAD_TIMESTAMP'}
        headers = [
            sql_identifier(column, index, used_headers)
            for index, column in enumerate(rows[0])
        ]
        data_rows = rows[1:]
        log(f'Processing {sheet_name} -> {table_name} ({len(data_rows)} rows)')

        source_value = f'{EXCEL_FILE} -> {table_name}'
        load_timestamp = datetime.now()
        columns = ', '.join(
            [f'"{header}"' for header in headers]
            + ['"LOAD_SOURCE"', '"LOAD_TIMESTAMP"']
        )
        lengths = column_lengths(data_rows, len(headers))
        column_definitions = ',\n    '.join(
            [
                f'"{header}" VARCHAR({length}) DEFAULT ' + "''"
                for header, length in zip(headers, lengths)
            ]
            + [
                '"LOAD_SOURCE" VARCHAR(100) DEFAULT ' + "''",
                '"LOAD_TIMESTAMP" TIMESTAMP DEFAULT CURRENT_TIMESTAMP',
            ]
        )
        if not table_exists(table_name):
            sql_file.write(f'CREATE TABLE {table_name} (\n')
            sql_file.write(f'    {column_definitions}\n);\n\n')
            log(f'Creating missing table {table_name}')
        else:
            log(f'Preserving existing table {table_name} and its historical rows')

        sql_file.write(
            f'DELETE FROM {table_name} '
            f'WHERE "LOAD_SOURCE" = {sql_value(source_value)};\n\n'
        )
        log(f'Removing only prior rows for source {source_value}')

        inserted = 0
        for row in data_rows:
            if all(cell is None for cell in row):
                continue
            padded_row = list(row[:len(headers)])
            padded_row.extend([None] * (len(headers) - len(padded_row)))
            values = ', '.join(
                [sql_value(cell) for cell in padded_row]
                + [sql_value(source_value), sql_value(load_timestamp)]
            )
            sql_file.write(
                f'INSERT INTO {table_name} ({columns}) '
                f'VALUES ({values});\n'
            )
            inserted += 1

        sql_file.write(f'-- Inserted {inserted} rows into {table_name}\n\n')
    except Exception as error:
        log(f'Error processing {sheet_name}: {error}')
        sql_file.write(f'-- ERROR in sheet {sheet_name}: {error}\n\n')
        raise


if __name__ == '__main__':
    sys.exit(main())
