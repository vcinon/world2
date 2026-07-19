#!/bin/bash

# Minecraft Server Startup Script
# Runs in background and disowns the process

# Configuration
SERVER_JAR="fabric-server-launch.jar"
MEMORY="1G"
SCREEN_NAME="minecraft"
LOG_FILE="server.log"
PID_FILE="server.pid"

# Java flags optimized for 1GB RAM
JAVA_FLAGS="-Xmx${MEMORY} -Xms${MEMORY} \
-XX:+UseG1GC \
-XX:+ParallelRefProcEnabled \
-XX:MaxGCPauseMillis=200 \
-XX:+UnlockExperimentalVMOptions \
-XX:+DisableExplicitGC \
-XX:+AlwaysPreTouch \
-XX:G1NewSizePercent=30 \
-XX:G1MaxNewSizePercent=40 \
-XX:G1HeapRegionSize=8M \
-XX:G1ReservePercent=20 \
-XX:G1HeapWastePercent=5 \
-XX:G1MixedGCCountTarget=4 \
-XX:InitiatingHeapOccupancyPercent=15 \
-XX:G1MixedGCLiveThresholdPercent=90 \
-XX:G1RSetUpdatingPauseTimePercent=5 \
-XX:SurvivorRatio=32 \
-XX:+PerfDisableSharedMem \
-XX:MaxTenuringThreshold=1 \
-Dusing.aikars.flags=https://mcflags.emc.gs \
-Daikars.new.flags=true"

# Function to check if server is already running
is_running() {
    if [ -f "$PID_FILE" ]; then
        local pid=$(cat "$PID_FILE")
        if kill -0 "$pid" 2>/dev/null; then
            return 0
        else
            rm -f "$PID_FILE"
        fi
    fi
    return 1
}

# Function to start server
start_server() {
    echo "================================="
    echo "Starting Minecraft Server"
    echo "Memory: $MEMORY"
    echo "Jar: $SERVER_JAR"
    echo "Screen: $SCREEN_NAME"
    echo "================================="
    
    # Create logs directory if it doesn't exist
    mkdir -p logs
    
    # Start timestamp
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting server..." >> "$LOG_FILE"
    
    # Method 1: Using screen (recommended - allows reattaching)
    if command -v screen &> /dev/null; then
        echo "Starting with screen (can reattach with: screen -r $SCREEN_NAME)"
        screen -dmS "$SCREEN_NAME" bash -c "java $JAVA_FLAGS -jar $SERVER_JAR nogui >> $LOG_FILE 2>&1"
        SCREEN_PID=$(screen -ls | grep "$SCREEN_NAME" | awk -F. '{print $1}' | awk '{print $1}')
        echo "$SCREEN_PID" > "$PID_FILE"
        echo "Server started with screen PID: $SCREEN_PID"
        
    # Method 2: Using nohup with disown
    else
        echo "Screen not found, using nohup + disown"
        nohup java $JAVA_FLAGS -jar $SERVER_JAR nogui >> "$LOG_FILE" 2>&1 &
        SERVER_PID=$!
        disown "$SERVER_PID"
        echo "$SERVER_PID" > "$PID_FILE"
        echo "Server started with PID: $SERVER_PID"
    fi
    
    echo "Process ID saved to: $PID_FILE"
    echo "Logs available at: $LOG_FILE"
    echo ""
    echo "Useful commands:"
    echo "  - View logs: tail -f $LOG_FILE"
    echo "  - Check status: ./start-server.sh status"
    echo "  - Stop server: ./start-server.sh stop"
    echo "================================="
}

# Function to stop server
stop_server() {
    if is_running; then
        local pid=$(cat "$PID_FILE")
        echo "Stopping server (PID: $pid)..."
        
        # Try graceful shutdown first
        if command -v screen &> /dev/null; then
            screen -S "$SCREEN_NAME" -X stuff "say Server shutting down in 10 seconds...$(printf '\r')"
            sleep 5
            screen -S "$SCREEN_NAME" -X stuff "save-all$(printf '\r')"
            sleep 3
            screen -S "$SCREEN_NAME" -X stuff "stop$(printf '\r')"
        else
            kill "$pid"
        fi
        
        # Wait for process to end
        for i in {1..30}; do
            if ! kill -0 "$pid" 2>/dev/null; then
                break
            fi
            echo -n "."
            sleep 1
        done
        echo ""
        
        # Force kill if still running
        if kill -0 "$pid" 2>/dev/null; then
            echo "Force stopping server..."
            kill -9 "$pid" 2>/dev/null
        fi
        
        rm -f "$PID_FILE"
        echo "Server stopped."
    else
        echo "Server is not running."
    fi
}

# Function to show status
show_status() {
    if is_running; then
        local pid=$(cat "$PID_FILE")
        echo "✅ Server is RUNNING"
        echo "   PID: $pid"
        echo "   Memory: $(ps -o rss= -p $pid | awk '{printf "%.1fMB", $1/1024}')"
        echo "   Uptime: $(ps -o etime= -p $pid)"
        
        if command -v screen &> /dev/null && screen -ls | grep -q "$SCREEN_NAME"; then
            echo "   Screen session: $SCREEN_NAME (reattach with: screen -r $SCREEN_NAME)"
        fi
        
        # Show last few lines of log
        echo ""
        echo "Last 5 log entries:"
        tail -n 5 "$LOG_FILE" 2>/dev/null || echo "No log file found."
    else
        echo "❌ Server is NOT running"
    fi
}

# Function to show help
show_help() {
    echo "Usage: $0 {start|stop|restart|status|attach|logs}"
    echo ""
    echo "Commands:"
    echo "  start   - Start server in background"
    echo "  stop    - Stop server gracefully"
    echo "  restart - Restart server"
    echo "  status  - Show server status"
    echo "  attach  - Attach to console (screen only)"
    echo "  logs    - Follow server logs"
    echo "  help    - Show this help"
}

# Main execution
case "${1:-start}" in
    start)
        if is_running; then
            echo "Server is already running!"
            show_status
        else
            start_server
        fi
        ;;
    stop)
        stop_server
        ;;
    restart)
        stop_server
        sleep 5
        start_server
        ;;
    status)
        show_status
        ;;
    attach)
        if command -v screen &> /dev/null; then
            if screen -ls | grep -q "$SCREEN_NAME"; then
                echo "Attaching to console (Ctrl+A then D to detach)..."
                sleep 2
                screen -r "$SCREEN_NAME"
            else
                echo "No screen session found. Is server running?"
            fi
        else
            echo "Screen not installed. Cannot attach."
        fi
        ;;
    logs)
        tail -f "$LOG_FILE"
        ;;
    help|--help|-h)
        show_help
        ;;
    *)
        echo "Unknown command: $1"
        show_help
        exit 1
        ;;
esac

exit 0
