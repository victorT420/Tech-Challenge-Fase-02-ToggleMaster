INSERT INTO api_keys (name, key_hash)
VALUES ('evaluation-local', encode(sha256(convert_to('tm_key_local', 'UTF8')), 'hex'))
ON CONFLICT (key_hash) DO NOTHING;
