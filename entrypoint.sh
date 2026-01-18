#!/bin/sh

# Start Wyoming bridge in background
python3 /usr/local/bin/wyoming_paroli.py &

# Start paroli-server with optional --debug
exec paroli-server \
  --encoder "$ENCODER_FILE" \
  --decoder "$DECODER_FILE" \
  -c "$CONFIG_FILE" \
  --accelerator rknn \
  --ip "$SERVER_IP" \
  --port "$SERVER_PORT" \
  ${DEBUG:+--debug}
