# syntax=docker/dockerfile:1.7
# Linux amd64 only. Keep the QuPath application libraries, including Linux
# OpenCV and JavaFX. The jpackage runtime does not include a java launcher.
FROM eclipse-temurin:25-jre-noble@sha256:e1f573688f5faf6da5726c0edc3a52bfd8b160f512532ba3aa5a37a79d5c9ffb AS jre
FROM python:3.12-slim-bookworm@sha256:632b142d1919e68b62ff253ce73cec78dc0ea7ae7809f096f50e36311ac3d0b2 AS python

FROM python AS upstream
ADD --checksum=sha256:5892ad283d9b574371064b26cc7c0be63d5c4c67d36576b06f2fe3857eb30a3f \
    https://github.com/qupath/qupath/releases/download/v0.7.1/QuPath-v0.7.1-Linux.tar.xz /qupath.tar.xz
ADD --checksum=sha256:c70da84781d6c13d21c8c8ad00c58b51636981cea66208e8654ce7801a1ba11c \
    https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-denoise/releases/download/v0.4.5/qupath-ci-denoise-0.4.5.jar /qupath-ci-denoise-0.4.5.jar
RUN python -c "import tarfile; t=tarfile.open('/qupath.tar.xz'); t.extractall('/tmp/', members=[m for m in t if m.name.startswith('QuPath/lib/app/')], filter='data')" \
    && test -s /tmp/QuPath/lib/app/qupath-0.7.1.jar \
    && chmod -R a+rX /tmp/QuPath/lib/app && chmod 644 /qupath-ci-denoise-0.4.5.jar

FROM python AS runtime
ENV DEBIAN_FRONTEND=noninteractive JAVA_HOME=/opt/java/openjdk \
    PATH=/opt/java/openjdk/bin:/usr/local/bin:/usr/bin:/bin \
    PYTHONDONTWRITEBYTECODE=1 PYTHONNOUSERSITE=1 PYTHONUTF8=1 PYTHONUNBUFFERED=1 \
    QUPATH_BASE=/opt/qupath-ci QUPATH_FULL_PYTHON=/usr/local/bin/python3 \
    OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1 NUMEXPR_NUM_THREADS=1 \
    MPLBACKEND=Agg HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates fonts-dejavu-core fontconfig libgtk-3-0 libgl1 libgomp1 libasound2 \
    libxrender1 libxtst6 libxi6 libxext6 libx11-6 libjpeg62-turbo libnss3 libopenslide0 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=jre /opt/java/openjdk /opt/java/openjdk
RUN java -version && python3 --version
COPY docker/requirements.lock /tmp/requirements.lock
RUN --mount=type=cache,target=/root/.cache/pip \
    python3 -m pip install --only-binary=:all: --no-deps -r /tmp/requirements.lock \
    && python3 -m pip check
COPY --from=upstream /tmp/QuPath/lib/app/ /opt/qupath-ci/app/
COPY --from=upstream /qupath-ci-denoise-0.4.5.jar /opt/qupath-ci/QuPathExtensions/extensions/
WORKDIR /opt/qupath-ci
ENV HOME=/tmp XDG_CACHE_HOME=/tmp/.cache MPLCONFIGDIR=/tmp/.mpl
# Optional CPU inference stack. Keep it independent of the JARs so updating
# an extension never requires reinstalling torch.
FROM runtime AS model-build
RUN apt-get update && apt-get install -y --no-install-recommends g++
COPY docker/models.lock /tmp/models.lock
RUN --mount=type=cache,target=/root/.cache/pip \
    PIP_CACHE_DIR=/root/.cache/pip SETUPTOOLS_SCM_PRETEND_VERSION_FOR_CELLPOSE3_LEGACY=1.1.0 \
    python3 -m pip wheel --no-deps -w /wheels -r /tmp/models.lock

FROM runtime AS model-deps
RUN --mount=type=bind,from=model-build,source=/wheels,target=/wheels \
    python3 -m pip install --no-index --no-deps /wheels/*.whl && python3 -m pip check

FROM runtime AS core
COPY --chmod=0755 docker/qupath-ci bin/qupath-ci
COPY --chmod=0644 docker/smoke.py bin/smoke.py
COPY QuPathExtensions/extensions/qupath-ci-*.jar QuPathExtensions/extensions/
RUN set -eu; for extension in workflow analysis hcs-ome-zarr dl-segmentation denoise \
        confluence deconvolve drift-correction object-classifier pixel-classifier \
        spectral-unmixing tools trackastra; do \
        set -- "QuPathExtensions/extensions/qupath-ci-$extension-"*.jar; \
        test "$#" -eq 1 && test -s "$1" || { echo "Expected one CI $extension JAR" >&2; exit 1; }; \
    done; chmod 644 QuPathExtensions/extensions/*.jar
USER 10001:10001
ENTRYPOINT ["/opt/qupath-ci/bin/qupath-ci"]

FROM model-deps AS cpu
# PyTorch asks getpass for a user name even on clusters with unmapped UIDs.
ENV USER=qupath LOGNAME=qupath
COPY --from=core /opt/qupath-ci/bin/ bin/
COPY --from=core /opt/qupath-ci/QuPathExtensions/extensions/ QuPathExtensions/extensions/
USER 10001:10001
ENTRYPOINT ["/opt/qupath-ci/bin/qupath-ci"]
