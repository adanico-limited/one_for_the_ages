import json
import os

key = os.environ["ASC_PRIVATE_KEY"]
key_id = os.environ["ASC_KEY_ID"]
issuer_id = os.environ["ASC_ISSUER_ID"]

# Write raw p8 file (used by app_store_connect_api_key via key_filepath)
with open("/tmp/asc_key.p8", "w") as f:
    f.write(key)

# Write JSON file (used by match via api_key_path)
data = {
    "key_id": key_id,
    "issuer_id": issuer_id,
    "key": key,
    "is_key_content_base64": False,
    "in_house": False,
}
with open("/tmp/asc_key.json", "w") as f:
    json.dump(data, f)

print("Written /tmp/asc_key.p8 and /tmp/asc_key.json")
