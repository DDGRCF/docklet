# 仅由 scripts/rig-eval --live 加载。外部 Hindsight 实例、模型和数据库只在本次临时目录内使用。
reference_pid=
reference_unit=
stop_reference() {
    [[ -n $reference_pid ]] || return 0
    # 只关闭本次随机命名的临时 scope，不能按进程名清理。
    systemctl --user stop "$reference_unit.scope" >/dev/null 2>&1 || kill -TERM "$reference_pid" 2>/dev/null || true
    wait "$reference_pid" || true
    reference_pid=
    if [[ -n $reference_home && -d $reference_home ]]; then rm -r -- "$reference_home"; fi
}

prepare_reference() {
    command -v uv >/dev/null || { echo '实时对照需要 uv' >&2; exit 1; }
    echo '安装隔离的 Hindsight 1.4.1 并下载 BGE FP32 和量化重排模型'
    (
        export HOME="$work" TMPDIR="$work" UV_CACHE_DIR="$work/uv" UV_PYTHON_INSTALL_DIR="$work/python" UV_NO_CONFIG=1
        export UV_CONCURRENT_DOWNLOADS=3 UV_CONCURRENT_INSTALLS=1
        uv venv --python 3.12 env
        uv pip install --quiet --only-binary=:all: --python env/bin/python 'hindsight-api-slim[embedded-db,local-onnx]==1.4.1'
    )
    local dir repo file weights
    for dir in embed rank; do
        mkdir "$dir"
        if [[ $dir == embed ]]; then
            repo=BAAI/bge-small-en-v1.5/resolve/5c38ec7c405ec4b44b94cc5a9bb96e735b38267a
            weights=onnx/model.onnx
        else
            weights=onnx/model_quantized.onnx
            repo=Xenova/ms-marco-MiniLM-L-6-v2/resolve/a09144355adeed5f58c8ed011d209bf8ee5a1fec
        fi
        for file in config.json tokenizer_config.json tokenizer.json "$weights"; do
            fetch "https://huggingface.co/$repo/$file" "$dir/${file##*/}"
        done
    done
    sha256sum --check --quiet "$fixtures/models.sha256"
    while read -r _ file; do
        fetch "$source_url/recall-cases/$file" "$file"
    done <"$fixtures/archives.sha256"
    sha256sum --check --quiet "$fixtures/archives.sha256"
}

local_request() {
    curl -q --noproxy '*' --max-time 90 -fsS -H 'Content-Type: application/json' "$@"
}

start_reference() {
    local port=$((21000+RANDOM)) dbport=$((21000+RANDOM)) attempt
    [[ $port != "$dbport" ]] || ((dbport+=1))
    reference_unit="rig-eval-${work##*.}-$1"
    local home="$work/instance-$1"
    reference_home=$home
    mkdir "$home"
    base="http://127.0.0.1:$port/v1/default/banks"
    systemd-run --user --scope --quiet --unit="$reference_unit" -p MemoryMax=1536M -p MemorySwapMax=0 \
        -p CPUQuota=100% -p TasksMax=96 env -i HOME="$home" TMPDIR="$home" XDG_CACHE_HOME="$home/cache" \
        PATH="$work/env/bin:/usr/bin:/bin" PYTHONDONTWRITEBYTECODE=1 PYTHONNOUSERSITE=1 \
        LITELLM_LOCAL_MODEL_COST_MAP=True HF_HUB_OFFLINE=1 HF_HUB_DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 \
        TRANSFORMERS_OFFLINE=1 OTEL_SDK_DISABLED=true OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 \
        MALLOC_ARENA_MAX=2 MALLOC_TRIM_THRESHOLD_=131072 RAYON_NUM_THREADS=1 TOKENIZERS_PARALLELISM=false \
        HINDSIGHT_API_DATABASE_URL="pg0://rigeval:$dbport" HINDSIGHT_API_LLM_PROVIDER=mock \
        HINDSIGHT_API_SKIP_LLM_VERIFICATION=true HINDSIGHT_API_ENABLE_DOCUMENT_IMPORT_API=true \
        HINDSIGHT_API_ENABLE_AUTO_CONSOLIDATION=false HINDSIGHT_API_ENABLE_OBSERVATIONS=false \
        HINDSIGHT_API_RETAIN_EXTRACTION_MODE=chunks HINDSIGHT_API_DB_POOL_MIN_SIZE=1 HINDSIGHT_API_DB_POOL_MAX_SIZE=4 \
        HINDSIGHT_API_WORKER_MAX_SLOTS=1 HINDSIGHT_API_WORKER_CONSOLIDATION_RESERVED_SLOTS=0 \
        HINDSIGHT_API_EMBEDDINGS_PROVIDER=onnx HINDSIGHT_API_EMBEDDINGS_ONNX_MODEL_PATH="$work/embed/model.onnx" \
        HINDSIGHT_API_EMBEDDINGS_ONNX_TOKENIZER_NAME_OR_PATH="$work/embed" HINDSIGHT_API_EMBEDDINGS_ONNX_DIMENSIONS=384 \
        HINDSIGHT_API_EMBEDDINGS_ONNX_MODEL_ID=BAAI/bge-small-en-v1.5 HINDSIGHT_API_EMBEDDINGS_ONNX_MAX_TOKENS=512 \
        HINDSIGHT_API_EMBEDDINGS_ONNX_POOLING=cls HINDSIGHT_API_EMBEDDINGS_ONNX_NORMALIZE=true \
        HINDSIGHT_API_EMBEDDINGS_ONNX_QUERY_PREFIX="" HINDSIGHT_API_EMBEDDINGS_ONNX_PASSAGE_PREFIX="" \
        HINDSIGHT_API_EMBEDDINGS_ONNX_BATCH_SIZE=4 HINDSIGHT_API_RERANKER_PROVIDER=onnx \
        HINDSIGHT_API_RERANKER_ONNX_MODEL_PATH="$work/rank/model_quantized.onnx" \
        HINDSIGHT_API_RERANKER_ONNX_TOKENIZER_NAME_OR_PATH="$work/rank" HINDSIGHT_API_RERANKER_ONNX_THREADS=1 \
        HINDSIGHT_API_RERANKER_ONNX_BATCH_SIZE=4 env/bin/hindsight-api --host 127.0.0.1 --port "$port" \
        >"$home/service.log" 2>&1 &
    reference_pid=$!
    for attempt in {1..90}; do
        kill -0 "$reference_pid" 2>/dev/null || break
        if grep -q "Uvicorn running on http://127.0.0.1:$port " "$home/service.log" &&
            local_request "http://127.0.0.1:$port/health" >/dev/null; then return 0; fi
        sleep 1
    done
    echo "临时 Hindsight 启动失败，请检查 uv、systemd 用户会话及 /tmp 剩余配额" >&2
    exit 1
}

import_bank() {
    local archive=$1 expected=$2 op state attempt
    local_request -X PUT -d '{}' "$bank" >/dev/null
    op=$(curl -q --noproxy '*' --max-time 60 -fsS -F "file=@$archive" "$bank/document-transfer" | jq -er .operation_id)
    for attempt in {1..240}; do
        local_request "$bank/operations/$op" -o status.json
        state=$(jq -er .status status.json)
        if [[ $state == completed ]]; then
            jq -e --argjson n "$expected" '.result_metadata.facts_imported==$n' status.json >/dev/null
            return
        fi
        [[ $state == running || $state == pending || $state == processing ]] || break
        sleep 0.5
    done
    echo "未完成导入 $archive" >&2
    exit 1
}

retain_batch() {
    local_request -d @input.json "$bank/memories" | jq -e '.success==true' >/dev/null
}

run_reference() {
    prepare_reference
    local id n i=0 j base bank
    mkdir live
    # 每七题更换一套 pg0，限制 WAL 和常驻内存增长。
    while read -r id; do
        if ((i%7==0)); then stop_reference; start_reference "$i"; fi
        ((i+=1))
        echo "Hindsight 召回 $i/19  $id"
        bank="$base/run-$id"
        import_bank "$id.zip" "$(jq -r --arg id "$id" '.facts[$id]|length' "$fixtures/suite.json")"
        jq -c --arg id "$id" '.cases[]|select(.id==$id)' "$fixtures/suite.json" >case.json
        jq '{items:[.decoys|to_entries[]|{content:.value.text,document_id:("decoy-"+(.key|tostring)),timestamp:.value.timestamp}|del(..|nulls)]}' case.json >input.json
        retain_batch
        jq '{query,query_timestamp}|del(..|nulls)' case.json >query.json
        j=0
        for n in 0 50 300; do
            while (( j<n )); do
                jq --argjson start "$j" '{items:.pool[$start:$start+25]}' "$fixtures/suite.json" >input.json
                retain_batch
                ((j+=25))
            done
            local_request -d @query.json "$bank/memories/recall" | jq -ce '[.results[].text]' >"live/$id-$n.json"
        done
    done < <(jq -r '.cases[].id' "$fixtures/suite.json")
    while read -r id; do
        bank="$base/pool-$id"
        local_request -X PUT -d '{}' "$bank" >/dev/null
        jq --arg id "$id" '.[]|select(.id==$id)|{items:[.texts|to_entries[]|{content:.value,document_id:("s"+(.key|tostring))}]}' "$fixtures/pools.json" >input.json
        retain_batch
        jq --arg id "$id" '.[]|select(.id==$id)|{query}' "$fixtures/pools.json" >query.json
        local_request -d @query.json "$bank/memories/recall" | jq -ce '[.results[].text]' >"live/$id.results"
    done < <(jq -r '.[].id' "$fixtures/pools.json")
    stop_reference
    start_reference science
    bank="$base/scifact"
    import_bank papers.zip 1812
    for i in {0..49}; do
        if ((i%10==0)); then echo "Hindsight SciFact  $i/50"; fi
        jq --argjson i "$i" '{query:.[$i].text,max_tokens:131072,budget:"high"}' queries.json >query.json
        local_request -d @query.json "$bank/memories/recall" | jq -ce '[.results[].document_id|select(.!=null)]' >"live/resp$i.json"
    done
    stop_reference
}
