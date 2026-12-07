FROM apache/airflow:3.3.2

COPY requirements.txt /requirements.txt
RUN python -m pip install --no-cache-dir -r /requirements.txt
