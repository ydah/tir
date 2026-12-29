#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p data
tmp=$(mktemp -d data/fetch.XXXXXX)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL https://raw.githubusercontent.com/azooKey/AJIMEE-Bench/main/JWTD_v2/v1/evaluation_items.json \
    -o "$tmp/ajimee.json"
jq -e 'length == 200 and all(.[]; .input and .context_text and (.expected_output | length > 0))' \
    "$tmp/ajimee.json" >/dev/null
mv "$tmp/ajimee.json" data/ajimee.json

curl -fsSL https://huggingface.co/api/datasets/xoughn/mck-bench -o "$tmp/repo.json"
path=$(jq -er '
    [.siblings[].rfilename | select(test("\\.jsonl?$"))]
    | if length == 1 then .[0] else error("Expected one JSON or JSONL file in MCK-Bench") end
' "$tmp/repo.json")
curl -fsSL "https://huggingface.co/datasets/xoughn/mck-bench/resolve/main/$path" -o "$tmp/source"
jq -es '
    if length == 1 and (.[0]|type) == "array" then .[0] else . end
    | if all(.[]; .group_id?) then group_by(.group_id)
      else map(if type == "array" then . else .sentences // .items // .cases // .examples end) end
    | if length == 400 and (add | length == 931)
         and all(.[]; type == "array" and length > 0)
         and all(.[][]; .reading and .context and (.answers | length > 0))
      then . else error("Expected 400 MCK-Bench groups with 931 sentences") end
' "$tmp/source" > "$tmp/mck.json"
mv "$tmp/mck.json" data/mck.json
