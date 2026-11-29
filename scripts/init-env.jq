def normalize_init_env:
  if length != 1 or (.[0] | type) != "object" then
    error("Expected one JSON object")
  else
    .[0] | with_entries(
      if (.key | test("^[A-Za-z_][A-Za-z0-9_]*\\z") | not)
        or (.value | type != "string") then
        error("Invalid environment entry")
      elif (.value | contains("\u0000")) then
        error("NUL is not supported")
      else .
      end
    )
  end;

def validate_init_env:
  try {ok: true, value: normalize_init_env}
  catch {ok: false, error: (
    if . == "Expected one JSON object"
      or . == "Invalid environment entry"
      or . == "NUL is not supported"
    then .
    else "Unable to validate initialization environment"
    end)};

def init_env_exports:
  to_entries[] | "export \(.key)=\(.value | @sh)";
