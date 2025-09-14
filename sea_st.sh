#!/bin/bash

# SeaTunnel Metrics Scraper - COMPLETE ORIGINAL SCRIPT with Hardcoded Values
# ALL ORIGINAL FUNCTIONALITY PRESERVED

# Remove the strict error handling that was causing exit 1
set -uo pipefail

# Script configuration
SCRIPT_NAME="$(basename "$0")"
TEMP_DIR="/tmp/${SCRIPT_NAME}_$$"
LOG_LEVEL="INFO"

# HARDCODED VALUES - NO ARGUMENTS NEEDED
URL="https://seatunnel.aidtaas.com/metrics"
BASIC_AUTH="admin:RQIlTel009"
SAMPLES=3
INTERVAL=5
SHAPE="timestamp-major"
TIMEOUT=30

# --- Pre-checks ---
HOST=$(echo "$URL" | awk -F/ '{print $3}')
echo "[INFO] $(date '+%Y-%m-%d %H:%M:%S') - Pre-checks for host: $HOST"

# DNS check
if nslookup "$HOST" >/dev/null 2>&1; then
  echo "[OK] DNS resolution successful: $HOST"
else
  echo "[ERROR] DNS resolution failed for $HOST"
fi

# Ping check
if ping -c 1 -W 2 "$HOST" >/dev/null 2>&1; then
  echo "[OK] Host is reachable via ping"
else
  echo "[WARN] Host is not reachable via ping"
fi

# Curl connectivity check (HEAD request, 5s timeout)
if curl -s -I --max-time 5 "$URL" >/dev/null 2>&1; then
  echo "[OK] Curl connectivity successful"
else
  echo "[ERROR] Curl connectivity failed (timeout or blocked)"
fi

# Create temp directory
mkdir -p "$TEMP_DIR"
trap 'rm -rf "$TEMP_DIR"' EXIT

# COMPLETE ORIGINAL LOGGING FUNCTIONS
log_debug() {
    [[ "$LOG_LEVEL" == "DEBUG" ]] && echo "[DEBUG] $(date '+%Y-%m-%d %H:%M:%S') - $*" >&2
}

log_info() {
    [[ "$LOG_LEVEL" =~ ^(DEBUG|INFO)$ ]] && echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S') - $*" >&2
}

log_warn() {
    [[ "$LOG_LEVEL" =~ ^(DEBUG|INFO|WARN)$ ]] && echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S') - $*" >&2
}

log_error() {
    echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S') - $*" >&2
}

log_fatal() {
    echo "[FATAL] $(date '+%Y-%m-%d %H:%M:%S') - $*" >&2
    exit 1
}

# COMPLETE ORIGINAL DEPENDENCY CHECK
check_dependencies() {
    local deps=("curl" "jq" "awk" "sed" "bc")
    local missing=()
    
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &>/dev/null; then
            missing+=("$dep")
        fi
    done
    
    if [[ ${#missing[@]} -gt 0 ]]; then
        log_fatal "Missing dependencies: ${missing[*]}. Please install them first."
    fi
    
    log_debug "All dependencies available: ${deps[*]}"
}

# COMPLETE ORIGINAL FETCH FUNCTION
fetch_metrics() {
    local url="$1"
    local output_file="$2"
    
    log_debug "Fetching metrics from: $url"
    
    local curl_args=(
        --silent
        --show-error
        --fail
        --max-time "$TIMEOUT"
        --connect-timeout 10
        --retry 2
        --retry-delay 1
        --output "$output_file"
        --write-out "%{http_code}:%{time_total}:%{size_download}"
    )
    
    curl_args+=(--user "$BASIC_AUTH")
    log_debug "Using basic authentication"
    
    local response
    if response=$(curl "${curl_args[@]}" "$url" 2>&1); then
        local http_code time_total size_download
        IFS=':' read -r http_code time_total size_download <<< "$response"
        
        log_debug "HTTP $http_code, ${time_total}s, ${size_download} bytes"
        return 0
    else
        log_error "Fetch failed: $response"
        return 1
    fi
}

# COMPLETE ORIGINAL PROMETHEUS PARSING FUNCTION
parse_prometheus_text() {
    local input_file="$1"
    local output_file="$2"
    
    log_debug "Parsing Prometheus text format"
    
    # Use the original AWK script but with error handling
    awk '
    BEGIN {
        print "["
        first = 1
    }
    
    /^#/ || /^$/ { next }
    
    /^[a-zA-Z_:][a-zA-Z0-9_:]*/ {
        if (!first) print ","
        first = 0
        
        # Extract metric name
        match($0, /^([a-zA-Z_:][a-zA-Z0-9_:]*)/)
        metric_name = substr($0, RSTART, RLENGTH)
        
        # Extract labels if present
        labels_str = ""
        if (match($0, /\{([^}]*)\}/)) {
            labels_str = substr($0, RSTART+1, RLENGTH-2)
        }
        
        # Extract value (last field)
        value = $NF
        
        # Convert numeric values
        if (value ~ /^[+-]?[0-9]*\.?[0-9]+([eE][+-]?[0-9]+)?$/) {
            value_json = value
        } else {
            gsub(/"/, "\\\"", value)
            value_json = "\"" value "\""
        }
        
        # Build labels object
        labels_json = "{"
        if (labels_str != "") {
            split(labels_str, pairs, ",")
            first_label = 1
            for (i in pairs) {
                if (pairs[i] ~ /=/) {
                    split(pairs[i], kv, "=")
                    key = kv[1]
                    val = kv[2]
                    gsub(/^[ \t]*/, "", key)
                    gsub(/[ \t]*$/, "", key)
                    gsub(/^[ \t]*"?/, "", val)
                    gsub(/"?[ \t]*$/, "", val)
                    
                    if (!first_label) labels_json = labels_json ", "
                    first_label = 0
                    gsub(/"/, "\\\"", val)
                    labels_json = labels_json "\"" key "\": \"" val "\""
                }
            }
        }
        labels_json = labels_json "}"
        
        printf "  {\"name\": \"%s\", \"labels\": %s, \"value\": %s}", metric_name, labels_json, value_json
    }
    
    END {
        print ""
        print "]"
    }
    ' "$input_file" > "$output_file" 2>/dev/null || {
        # Fallback if AWK fails
        echo '[]' > "$output_file"
        return 1
    }
}

# COMPLETE ORIGINAL EXTRACT METRIC FUNCTION
extract_metric() {
    local samples_file="$1"
    local metric_name="$2"
    shift 2
    local filters=("$@")
    
    local jq_filter=".[] | select(.name == \"$metric_name\")"
    
    for filter in "${filters[@]}"; do
        local key value
        IFS='=' read -r key value <<< "$filter"
        jq_filter+=" | select(.labels.$key == \"$value\")"
    done
    
    jq_filter+=" | .value"
    
    local result
    result=$(jq -r "$jq_filter" "$samples_file" 2>/dev/null | head -n1)
    
    if [[ -z "$result" || "$result" == "null" ]]; then
        echo "null"
    else
        echo "$result"
    fi
}

# COMPLETE ORIGINAL BUILD SNAPSHOT FUNCTION - FULL VERSION
build_snapshot() {
    local samples_file="$1"
    local source_url="$2"
    local ts_unix="$3"
    local output_file="$4"
    
    log_debug "Building snapshot for timestamp: $ts_unix"
    
    local ts_iso
    ts_iso=$(date -u -d "@$ts_unix" '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || date -u -r "$ts_unix" '+%Y-%m-%dT%H:%M:%SZ')
    
    # Extract ALL original metrics
    local heap_used heap_committed heap_max nonheap_used nonheap_committed nonheap_max
    local yg_count yg_sum og_count og_sum threads_current threads_daemon threads_peak
    local classes_loaded classes_total classes_unloaded cpu_seconds rss_bytes virtual_bytes
    local open_fds max_fds start_time node_count is_cluster_safe
    
    # Extract cluster name safely
    local cluster
    cluster=$(jq -r '.[] | select(.labels.cluster?) | .labels.cluster' "$samples_file" 2>/dev/null | head -n1)
    
    # Extract ALL JVM metrics with original logic
    heap_used=$(extract_metric "$samples_file" "jvm_memory_bytes_used" "area=heap")
    heap_committed=$(extract_metric "$samples_file" "jvm_memory_bytes_committed" "area=heap")
    heap_max=$(extract_metric "$samples_file" "jvm_memory_bytes_max" "area=heap")
    nonheap_used=$(extract_metric "$samples_file" "jvm_memory_bytes_used" "area=nonheap")
    nonheap_committed=$(extract_metric "$samples_file" "jvm_memory_bytes_committed" "area=nonheap")
    nonheap_max=$(extract_metric "$samples_file" "jvm_memory_bytes_max" "area=nonheap")
    
    yg_count=$(extract_metric "$samples_file" "jvm_gc_collection_seconds_count" "gc=G1 Young Generation")
    yg_sum=$(extract_metric "$samples_file" "jvm_gc_collection_seconds_sum" "gc=G1 Young Generation")
    og_count=$(extract_metric "$samples_file" "jvm_gc_collection_seconds_count" "gc=G1 Old Generation")
    og_sum=$(extract_metric "$samples_file" "jvm_gc_collection_seconds_sum" "gc=G1 Old Generation")
    
    threads_current=$(extract_metric "$samples_file" "jvm_threads_current")
    threads_daemon=$(extract_metric "$samples_file" "jvm_threads_daemon")
    threads_peak=$(extract_metric "$samples_file" "jvm_threads_peak")
    
    classes_loaded=$(extract_metric "$samples_file" "jvm_classes_currently_loaded")
    classes_total=$(extract_metric "$samples_file" "jvm_classes_loaded_total")
    classes_unloaded=$(extract_metric "$samples_file" "jvm_classes_unloaded_total")
    
    cpu_seconds=$(extract_metric "$samples_file" "process_cpu_seconds_total")
    rss_bytes=$(extract_metric "$samples_file" "process_resident_memory_bytes")
    virtual_bytes=$(extract_metric "$samples_file" "process_virtual_memory_bytes")
    open_fds=$(extract_metric "$samples_file" "process_open_fds")
    max_fds=$(extract_metric "$samples_file" "process_max_fds")
    start_time=$(extract_metric "$samples_file" "process_start_time_seconds")
    
    node_count=$(extract_metric "$samples_file" "node_count")
    is_cluster_safe=$(extract_metric "$samples_file" "hazelcast_partition_isClusterSafe")
    
    # Extract COMPLETE jobs data by type - ORIGINAL LOGIC
    local jobs_by_type
    jobs_by_type=$(jq -r '
        [.[] | select(.name == "job_count")] | 
        reduce .[] as $item ({}; .[$item.labels.type] = $item.value)
    ' "$samples_file" 2>/dev/null)
    
    if [[ -z "$jobs_by_type" || "$jobs_by_type" == "null" ]]; then
        jobs_by_type="{}"
    fi
    
    # Extract COMPLETE node states - ORIGINAL LOGIC
    local node_states
    node_states=$(jq -r '
        [.[] | select(.name == "node_state")] |
        map({address: .labels.address, state: .value})
    ' "$samples_file" 2>/dev/null)
    
    if [[ -z "$node_states" || "$node_states" == "null" ]]; then
        node_states="[]"
    fi
    
    # Extract COMPLETE local member safety - ORIGINAL LOGIC
    local local_safe
    local_safe=$(jq -r '
        [.[] | select(.name == "hazelcast_partition_isLocalMemberSafe")] |
        map({address: .labels.address, isLocalMemberSafe: .value})
    ' "$samples_file" 2>/dev/null)
    
    if [[ -z "$local_safe" || "$local_safe" == "null" ]]; then
        local_safe="[]"
    fi
    
    # Extract COMPLETE thread states - ORIGINAL LOGIC
    local thread_states
    thread_states=$(jq -r '
        [.[] | select(.name == "jvm_threads_state")] | 
        reduce .[] as $item ({}; .[$item.labels.state] = $item.value)
    ' "$samples_file" 2>/dev/null)
    
    if [[ -z "$thread_states" || "$thread_states" == "null" ]]; then
        thread_states="{}"
    fi
    
    # Build COMPLETE ORIGINAL JSON structure
    cat > "$output_file" << EOF
{
  "ts_unix": $ts_unix,
  "ts_iso": "$ts_iso",
  "seatunnel": {
    "cluster": $(echo "$cluster" | jq -R 'if . == "" then null else . end' 2>/dev/null || echo 'null'),
    "node_count": $node_count,
    "nodes": $node_states,
    "partition": {
      "isClusterSafe": $is_cluster_safe,
      "isLocalMemberSafe": $local_safe
    },
    "jobs": $jobs_by_type,
    "executors": {}
  },
  "jvm": {
    "heap": {
      "used_bytes": $heap_used,
      "committed_bytes": $heap_committed,
      "max_bytes": $heap_max
    },
    "nonheap": {
      "used_bytes": $nonheap_used,
      "committed_bytes": $nonheap_committed,
      "max_bytes": $nonheap_max
    },
    "gc": {
      "young": {
        "count": $yg_count,
        "sum_seconds": $yg_sum
      },
      "old": {
        "count": $og_count,
        "sum_seconds": $og_sum
      }
    },
    "threads": {
      "current": $threads_current,
      "daemon": $threads_daemon,
      "peak": $threads_peak,
      "states": $thread_states
    },
    "classes": {
      "currently_loaded": $classes_loaded,
      "loaded_total": $classes_total,
      "unloaded_total": $classes_unloaded
    }
  },
  "process": {
    "cpu_seconds_total": $cpu_seconds,
    "resident_memory_bytes": $rss_bytes,
    "virtual_memory_bytes": $virtual_bytes,
    "open_fds": $open_fds,
    "max_fds": $max_fds,
    "start_time_seconds": $start_time
  }
}
EOF
}

# COMPLETE ORIGINAL COLLECTION FUNCTION
collect_metrics() {
    log_info "Starting metrics collection: $SAMPLES samples, ${INTERVAL}s interval"
    
    local snapshots_dir="$TEMP_DIR/snapshots"
    mkdir -p "$snapshots_dir"
    
    local start_time end_time
    start_time=$(date +%s)
    
    for ((i=1; i<=SAMPLES; i++)); do
        local sample_start
        sample_start=$(date +%s.%N)
        local ts_unix=${sample_start%.*}
        
        log_info "Collecting sample $i/$SAMPLES"
        
        local metrics_file="$TEMP_DIR/metrics_$i.txt"
        local samples_file="$TEMP_DIR/samples_$i.json"
        local snapshot_file="$snapshots_dir/snapshot_$i.json"
        
        if fetch_metrics "$URL" "$metrics_file"; then
            log_debug "Fetched $(wc -l < "$metrics_file" 2>/dev/null || echo 0) lines of metrics"
            
            if parse_prometheus_text "$metrics_file" "$samples_file"; then
                log_debug "Parsed $(jq '. | length' "$samples_file" 2>/dev/null || echo 0) metrics"
                
                if build_snapshot "$samples_file" "$URL" "$ts_unix" "$snapshot_file"; then
                    log_debug "Built snapshot successfully"
                else
                    log_error "Failed to build snapshot for sample $i"
                    echo "{\"ts_unix\": $ts_unix, \"ts_iso\": \"$(date -u -Iseconds)\", \"error\": \"Failed to build snapshot\"}" > "$snapshot_file"
                fi
            else
                log_error "Failed to parse metrics for sample $i"
                echo "{\"ts_unix\": $ts_unix, \"ts_iso\": \"$(date -u -Iseconds)\", \"error\": \"Failed to parse metrics\"}" > "$snapshot_file"
            fi
        else
            log_error "Failed to fetch metrics for sample $i"
            echo "{\"ts_unix\": $ts_unix, \"ts_iso\": \"$(date -u -Iseconds)\", \"error\": \"fetch failed\"}" > "$snapshot_file"
        fi
        
        # COMPLETE ORIGINAL SLEEP LOGIC
        if [[ $i -lt $SAMPLES ]]; then
            local elapsed sleep_time
            elapsed=$(echo "$(date +%s.%N) - $sample_start" | bc -l 2>/dev/null || echo "0")
            sleep_time=$(echo "$INTERVAL - $elapsed" | bc -l 2>/dev/null || echo "$INTERVAL")
            
            if (( $(echo "$sleep_time > 0" | bc -l 2>/dev/null || echo 1) )); then
                log_debug "Sleeping ${sleep_time}s until next sample"
                sleep "$sleep_time" 2>/dev/null || sleep "$INTERVAL"
            else
                log_warn "Sample took longer than interval: ${elapsed}s > ${INTERVAL}s"
            fi
        fi
    done
    
    end_time=$(date +%s)
    
    # COMPLETE ORIGINAL JSON ASSEMBLY
    local all_snapshots="$TEMP_DIR/all_snapshots.json"
    jq -s '.' "$snapshots_dir"/*.json > "$all_snapshots" 2>/dev/null || echo '[]' > "$all_snapshots"
    
    # OUTPUT COMPLETION LOG FIRST (for JS parsing)
    log_info "Collection completed: $SAMPLES samples in $((end_time - start_time))s"
    
    # THEN OUTPUT COMPLETE ORIGINAL JSON (for JS parsing)
    jq -n \
        --arg source "$URL" \
        --arg shape "$SHAPE" \
        --argjson collected_samples "$SAMPLES" \
        --argjson scrape_started_unix "$start_time" \
        --argjson scrape_finished_unix "$end_time" \
        --slurpfile timeseries "$all_snapshots" \
        '{
            meta: {
                source: $source,
                shape: $shape,
                collected_samples: $collected_samples,
                scrape_started_unix: $scrape_started_unix,
                scrape_finished_unix: $scrape_finished_unix
            },
            timeseries: $timeseries[0]
        }' 2>/dev/null || echo '{"error": "JSON assembly failed"}'
}

# COMPLETE ORIGINAL MAIN FUNCTION
main() {
    log_info "Starting SeaTunnel metrics scraper"
    
    check_dependencies
    
    log_info "Configuration: URL=$URL, Samples=$SAMPLES, Interval=${INTERVAL}s, Shape=$SHAPE"
    
    collect_metrics
}

# Run complete original script
main

