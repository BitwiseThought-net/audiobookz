FROM ubuntu:26.04

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# ffmpeg provides ffprobe; jq builds the JSON output.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ffmpeg jq \
 && rm -rf /var/lib/apt/lists/*

COPY extract_file_info.sh docker-entrypoint.sh /app/
# A Windows checkout may have CRLF line endings, which Bash cannot run.
RUN sed -i 's/\r$//' /app/*.sh

ENTRYPOINT ["bash", "/app/docker-entrypoint.sh"]
