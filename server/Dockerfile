FROM python:3.13-alpine
RUN adduser -D -H -u 10001 reports && mkdir /data && chown reports /data
COPY reports.py /app/reports.py
USER reports
VOLUME /data
ENV PYTHONDONTWRITEBYTECODE=1
HEALTHCHECK --interval=60s --timeout=5s CMD ["wget", "-qO-", "http://127.0.0.1:8080/health"]
CMD ["python", "/app/reports.py"]
