FROM python:3.12-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py worker.py ./

# FAULTY=broken produces the "bad revision" image used by deployment scenarios.
ARG FAULTY=0
ENV APP_REVISION=${FAULTY}

EXPOSE 8000 8001
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8000"]
