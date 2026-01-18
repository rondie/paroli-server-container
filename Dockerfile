 syntax=docker/dockerfile:1

########## BUILD STAGE ##########
FROM debian:bookworm-slim as builder

ENV DEBIAN_FRONTEND=noninteractive \
    RKNN_VERSION=v2.3.2 \
    ONNXRUNTIME_VERSION=v1.23.2

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    cmake \
    git \
    wget \
    curl \
    unzip \
    python3 \
    python3-pip \
    python3-dev \
    pkg-config \
    autoconf \
    automake \
    libtool \
    libjsoncpp-dev \
    uuid-dev \
    libssl-dev \
    doxygen \
    libopus-dev \
    libfmt-dev \
    libspdlog-dev \
    nlohmann-json3-dev \
    xtensor-dev \
    libogg-dev \
    libsoxr-dev \
    zlib1g-dev \
    libcurl4-openssl-dev \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Install ONNX Runtime
WORKDIR /opt
RUN wget https://github.com/microsoft/onnxruntime/releases/download/${ONNXRUNTIME_VERSION}/onnxruntime-linux-aarch64-${ONNXRUNTIME_VERSION#v}.tgz && \
    tar -xzf onnxruntime-linux-aarch64-${ONNXRUNTIME_VERSION#v}.tgz && \
    mv onnxruntime-linux-aarch64-${ONNXRUNTIME_VERSION#v} onnxruntime && \
    rm onnxruntime-linux-aarch64-${ONNXRUNTIME_VERSION#v}.tgz

ENV ONNX_LIB_PATH=/opt/onnxruntime/lib \
    ONNX_INCLUDE_PATH=/opt/onnxruntime/include

# Install libopusenc from source
RUN git clone --depth 1 https://github.com/xiph/libopusenc.git && \
    cd libopusenc && \
    ./autogen.sh && ./configure && make -j$(nproc) && make install && \
    cd .. && rm -rf libopusenc

# Build and install espeak-ng (Rhasspy fork)
RUN git clone --depth 1 https://github.com/rhasspy/espeak-ng.git && \
    cd espeak-ng && \
    ./autogen.sh && \
    ./configure --prefix=/usr && \
    make -j$(nproc) && \
    make install && \
    cd .. && rm -rf espeak-ng

# Install RKNN toolkit from PyPI and get runtime libs from GitHub
# NOTE: Using airockchip repo (active), not rockchip-linux (deprecated)
RUN pip3 install --break-system-packages rknn-toolkit-lite2==${RKNN_VERSION#v} && \
    curl -L -o rknn.zip https://github.com/airockchip/rknn-toolkit2/archive/refs/tags/${RKNN_VERSION}.zip && \
    unzip rknn.zip && \
    RKNN_DIR="rknn-toolkit2-${RKNN_VERSION#v}" && \
    mkdir -p /opt/rknn && \
    cp ${RKNN_DIR}/rknpu2/runtime/Linux/librknn_api/aarch64/*.so /opt/rknn/ && \
    cp ${RKNN_DIR}/rknpu2/runtime/Linux/librknn_api/include/rknn_api.h /usr/include/ && \
    rm -rf rknn.zip ${RKNN_DIR}

# Build piper-phonemize
RUN git clone --depth 1 https://github.com/rhasspy/piper-phonemize.git && \
    export CPLUS_INCLUDE_PATH="${ONNX_INCLUDE_PATH}:/usr/include/espeak-ng" && \
    export LIBRARY_PATH="${ONNX_LIB_PATH}:/usr/lib" && \
    export LD_LIBRARY_PATH=/usr/lib && \
    pip3 install --break-system-packages ./piper-phonemize && \
    mkdir -p /usr/include/piper-phonemize && \
    cp piper-phonemize/src/*.hpp /usr/include/piper-phonemize/ && \
    cp piper-phonemize/src/*.h /usr/include/piper-phonemize/ && \
    cd piper-phonemize && rm -rf build && mkdir build && cd build && \
    cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_EXE_LINKER_FLAGS="-lespeak-ng" && make -j$(nproc) && make install && \
    cd ../.. && rm -rf piper-phonemize

# Build and install Drogon
RUN git clone --depth 1 --recurse-submodules https://github.com/drogonframework/drogon.git && \
    cd drogon && \
    mkdir -p build && cd build && \
    cmake .. -DCMAKE_BUILD_TYPE=Release && \
    make -j$(nproc) && make install && \
    cd ../.. && rm -rf drogon

# Clone and build Paroli
WORKDIR /workspace
RUN git clone https://github.com/marty1885/paroli.git && \
    cd paroli && mkdir -p build && cd build && \
    cmake .. \
        -D CMAKE_BUILD_TYPE=Release \
        -D USE_RKNN=ON \
        -D ORT_ROOT=/opt/onnxruntime \
        -D PIPER_PHONEMIZE_ROOT=/opt/piper-phonemize \
        -D CMAKE_INCLUDE_PATH="/usr/include/piper-phonemize:/opt/rknn:/usr/include/espeak-ng" \
        -D CMAKE_LIBRARY_PATH="/opt/rknn:/usr/local/lib:/usr/lib" \
        -D CMAKE_EXE_LINKER_FLAGS="-L/opt/rknn -lespeak-ng" && \
    make -j$(nproc) && \
    strip --strip-unneeded paroli-server paroli-cli

########## RUNTIME STAGE ##########
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    libjsoncpp25 \
    libuuid1 \
    libssl3 \
    libopus0 \
    libfmt9 \
    libspdlog1.10 \
    libogg0 \
    libsoxr0 \
    zlib1g \
    libcurl4 \
    espeak-ng-data \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Copy built libraries
COPY --from=builder /usr/local/lib/lib*.so* /usr/local/lib/

# Copy ONNX Runtime and RKNN
COPY --from=builder /opt/onnxruntime/lib /opt/onnxruntime/lib
COPY --from=builder /opt/rknn /opt/rknn

# Copy espeak-ng data and library
COPY --from=builder /usr/share/espeak-ng-data /usr/share/espeak-ng-data
COPY --from=builder /usr/lib/libespeak-ng.so* /usr/lib/

# Copy binaries and web content
COPY --from=builder /workspace/paroli/build/paroli-server /usr/bin/paroli-server
COPY --from=builder /workspace/paroli/build/paroli-cli /usr/bin/paroli-cli
COPY --from=builder /workspace/paroli/paroli-server/web-content /web-content

# Update library cache
RUN ldconfig

EXPOSE $SERVER_PORT

ENV LD_LIBRARY_PATH="/opt/rknn:/opt/onnxruntime/lib:/usr/lib:/usr/local/lib"

HEALTHCHECK --interval=1m --timeout=15s --retries=3 --start-period=10s \
    CMD curl --connect-timeout 15 --silent --show-error http://127.0.0.1:${SERVER_PORT}/api/v1/synthesise || exit 1

ENTRYPOINT paroli-server --encoder "$ENCODER_FILE" --decoder "$DECODER_FILE" -c "$CONFIG_FILE" --accelerator rknn --ip "$SERVER_IP" --port "$SERVER_PORT" ${DEBUG:+--debug}