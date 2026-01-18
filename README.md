# Paroli Server Container

Containerized [Paroli](https://github.com/marty1885/paroli) Piper TTS server optimized for Rockchip RK35XX NPU acceleration.

## Overview

This project provides a Docker container for running the Paroli streaming text-to-speech server with RKNN (Rockchip Neural Network) acceleration. It's designed for ARM64 devices with Rockchip NPUs such as the RK3588.

## Features

- RKNN NPU acceleration for fast inference
- Multi-stage Docker build for minimal image size
- Health check endpoint
- Configurable via environment variables
- Memory-limited container (256MB)
- CPU affinity optimized for RK3588 (cores 4-7)

## Prerequisites

- ARM64 device with Rockchip RK35XX NPU (e.g., RK3588)
- Docker and Docker Compose
- NPU kernel driver installed on host

## Quick Start

### 1. Download Models

```bash
mkdir -p /docker/paroli-server/models && cd /docker/paroli-server/models
wget https://huggingface.co/marty1885/streaming-piper/resolve/main/ljspeech/config.json
wget https://huggingface.co/marty1885/streaming-piper/resolve/main/ljspeech/encoder.onnx
wget https://huggingface.co/marty1885/streaming-piper/resolve/main/ljspeech/decoder.rknn
```

### 2. Build and Run

```bash
# Using Docker Compose (recommended)
docker compose up -d

# Or build manually
docker build -t paroli-server:latest .
```

## Configuration

### Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `ENCODER_FILE` | `/models/encoder.onnx` | Path to encoder model |
| `DECODER_FILE` | `/models/decoder.rknn` | Path to RKNN decoder model |
| `CONFIG_FILE` | `/models/config.json` | Path to model config |
| `SERVER_IP` | `0.0.0.0` | Server bind address |
| `SERVER_PORT` | `8848` | Server port |
| `DEBUG` | `0` | Enable debug mode (set to `1`) |

## Build Details

The Dockerfile uses a multi-stage build:

**Build stage:**
- ONNX Runtime v1.23.2
- RKNN Toolkit v2.3.2
- espeak-ng (Rhasspy fork)
- piper-phonemize
- Drogon web framework

**Runtime stage:**
- Minimal Debian bookworm-slim base
- Only required runtime libraries

## Sources

- [Paroli](https://github.com/marty1885/paroli) - Piper TTS streaming server
- [Streaming Piper Models](https://huggingface.co/marty1885/streaming-piper) - Pre-trained models

## License

See the [Paroli repository](https://github.com/marty1885/paroli) for license information.
