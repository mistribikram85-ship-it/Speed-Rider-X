FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates wget unzip \
    libfontconfig1 libx11-6 libxcursor1 libxinerama1 libxrandr2 libxi6 \
    libgl1 libglu1-mesa libasound2 libpulse0 \
 && rm -rf /var/lib/apt/lists/*
RUN wget -q https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip \
 && unzip -q Godot_v4.3-stable_linux.x86_64.zip \
 && mv Godot_v4.3-stable_linux.x86_64 /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm Godot_v4.3-stable_linux.x86_64.zip
WORKDIR /app
COPY . .
RUN godot --headless --import || true
CMD ["godot", "--headless", "--path", "/app", "--", "--server"]
