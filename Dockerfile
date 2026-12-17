# Image for running the bluesky-nexus HDF5 writer as a service.
#
# The writer is selected by the module passed as arguments, e.g.
#   docker run IMAGE bluesky_nexus.dispatchers.zmq  /data <zmq_ip> <zmq_port>
#   docker run IMAGE bluesky_nexus.dispatchers.kafka /data <brokers> <group> <topic>

# The build stage installs the project into a venv.
FROM ghcr.io/diamondlightsource/ubuntu-devcontainer:resolute AS build

WORKDIR /app
# .git is copied too: setuptools_scm needs it to compute the package version.
COPY . /app

# Install python in a known location so it can be copied into the runtime image.
ENV UV_PYTHON_INSTALL_DIR=/python

# Sync the project (non-editable) with both dispatcher extras, without dev dependencies.
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --locked --no-editable --no-dev --extra zmq --extra kafka --managed-python

# The runtime stage only contains python and the built venv.
FROM ubuntu:resolute AS runtime

COPY --from=build /python /python
COPY --from=build /app/.venv /app/.venv
# Readable by any uid, so k8s can run the pod as the uid that should own the data.
RUN chmod -R o+rX /app /python

ENV PATH=/app/.venv/bin:$PATH \
    # Flush log lines immediately so they show up in `kubectl logs`.
    PYTHONUNBUFFERED=1 \
    # HDF5 file locking fails on many network filesystems (NFS/GPFS PVCs).
    HDF5_USE_FILE_LOCKING=FALSE

# Default output directory; mount a volume here.
RUN mkdir -p /data && chown 1000:1000 /data
WORKDIR /data

USER 1000

ENTRYPOINT ["python", "-m"]
CMD ["bluesky_nexus.dispatchers.zmq", "--help"]
