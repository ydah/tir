#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p data
tmp=$(mktemp -d data/fetch.XXXXXX)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL https://raw.githubusercontent.com/azooKey/AJIMEE-Bench/06753ff9d9195b83bd1195bf6766c7b51a5ba60e/JWTD_v2/v1/evaluation_items.json \
    -o "$tmp/ajimee.json"
jq -e 'length == 200 and all(.[]; .input and .context_text and (.expected_output | length > 0))' \
    "$tmp/ajimee.json" >/dev/null

curl -fsSL https://huggingface.co/datasets/xoughn/mck-bench/resolve/831aa92b3a28b2b531755c7592dfebaaded434ac/items.jsonl \
    -o "$tmp/items.jsonl"
jq -es '
    def nonempty_string: type == "string" and length > 0;
    if length == 931 and all(.[]; type == "object"
         and (.set_id | nonempty_string)
         and (.reading | nonempty_string)
         and (.context | type == "string")
         and (.answers | type == "array" and length > 0 and all(.[]; nonempty_string)))
    then group_by(.set_id)
    else error("Expected 931 valid MCK-Bench items") end
    | if length == 400 then . else error("Expected 400 MCK-Bench sets") end
' "$tmp/items.jsonl" > "$tmp/mck.json"
printf '%s  %s\n' \
    e80cfc8499f9bc64b027dc8560c42ca602e4bc7b8ed32ad8eaea69378451f126 "$tmp/items.jsonl" \
    e9eb668fd6aa14b1e26436f429b5550108af0a1dfd443b8cea0bcb3ab3028fca "$tmp/ajimee.json" \
    | shasum -a 256 -c --quiet

mv "$tmp/ajimee.json" "$tmp/mck.json" data/
