#!/bin/sh

config_path=$1

# 一時ファイルのパス
AIRPORT_DATA_FILE="/tmp/airport_codes.csv"
COUNTRY_DATA_FILE="/tmp/country_codes.csv"

# データをキャッシュする関数
cache_data() {
    # 空港データをキャッシュ（ファイルが存在しないか24時間以上古い場合のみダウンロード）
    if [ ! -f "$AIRPORT_DATA_FILE" ] || [ $(find "$AIRPORT_DATA_FILE" -mtime +1 2>/dev/null | wc -l) -gt 0 ]; then
        echo "Downloading airport data..." >&2
        curl -s "https://raw.githubusercontent.com/datasets/airport-codes/master/data/airport-codes.csv" > "$AIRPORT_DATA_FILE"
    fi
    
    # 国データをキャッシュ
    if [ ! -f "$COUNTRY_DATA_FILE" ] || [ $(find "$COUNTRY_DATA_FILE" -mtime +1 2>/dev/null | wc -l) -gt 0 ]; then
        echo "Downloading country data..." >&2
        curl -s "https://raw.githubusercontent.com/lukes/ISO-3166-Countries-with-Regional-Codes/master/all/all.csv" > "$COUNTRY_DATA_FILE"
    fi
}

get_cf_loc() {
    curl -s $1 | grep colo | cut -d= -f2
}

# 空港コードから国名を取得する関数
get_country_from_airport() {
    airport_code=$1
    
    # キャッシュされたデータから国コードを取得（large_airportを優先）
    country_code=$(grep -i ",$airport_code," "$AIRPORT_DATA_FILE" | \
                  grep "large_airport" | \
                  head -1 | \
                  cut -d, -f6 | \
                  tr -d '"')
    
    # large_airportが見つからない場合は、他のタイプも検索
    if [ -z "$country_code" ] || [ "$country_code" = "" ]; then
        country_code=$(grep -i ",$airport_code," "$AIRPORT_DATA_FILE" | \
                      head -1 | \
                      cut -d, -f6 | \
                      tr -d '"')
    fi
    
    # 国コードから国名を取得（キャッシュされたデータを使用）
    if [ -n "$country_code" ] && [ "$country_code" != "" ]; then
        country_name=$(grep ",$country_code," "$COUNTRY_DATA_FILE" | \
                      head -1 | \
                      cut -d, -f1 | \
                      tr -d '"')
        
        # まだ見つからない場合は国コードをそのまま返す
        if [ -z "$country_name" ] || [ "$country_name" = "" ]; then
            echo "$country_code"
        else
            echo "$country_name"
        fi
    else
        echo "Unknown"
    fi
}

# データをキャッシュ
cache_data

# Cloudflareのロケーションを取得
loc_jiskey=$(get_cf_loc https://jiskey.dev/cdn-cgi/trace)
loc_media_proxy=$(get_cf_loc https://media-proxy.jiskey.dev/cdn-cgi/trace)
loc_fdma=$(get_cf_loc https://fdma.jiskey.dev/cdn-cgi/trace)
loc_jj1guj=$(get_cf_loc https://jj1guj.net/cdn-cgi/trace)
loc_dekunobou=$(get_cf_loc https://dekunobou.jj1guj.net/cdn-cgi/trace)

# 国名を取得
country_jiskey=$(get_country_from_airport $loc_jiskey)
country_media_proxy=$(get_country_from_airport $loc_media_proxy)
country_fdma=$(get_country_from_airport $loc_fdma)
country_jj1guj=$(get_country_from_airport $loc_jj1guj)
country_dekunobou=$(get_country_from_airport $loc_dekunobou)

text="Cloudflare Edge Locations:
jiskey: $loc_jiskey ($country_jiskey)
media-proxy: $loc_media_proxy ($country_media_proxy)
fdma: $loc_fdma ($country_fdma)
jj1guj's homepage: $loc_jj1guj ($country_jj1guj)
dekunobou: $loc_dekunobou ($country_dekunobou)
source: https://github.com/jj1guj/jiskey_cf_edge_check"

misskey_server_url=$(jq -r '.misskey_server_url' "$config_path")
misskey_api_key=$(jq -r '.misskey_api_key' "$config_path")

# jqを使用してJSONを安全に構築
json_payload=$(jq -n \
  --arg api_key "$misskey_api_key" \
  --arg text "$text" \
  '{i: $api_key, text: $text}')

curl -XPOST -H 'Content-Type:application/json' -d "$json_payload" "$misskey_server_url/api/notes/create"
