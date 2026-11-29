def validate_env_entry:
  if (.key | test("^[A-Za-z_][A-Za-z0-9_]*\\z") | not) then
    error("Invalid environment entry")
  elif .value == null then
    empty
  elif (.value | type != "string") then
    error("Invalid environment entry")
  elif (.value | contains("\u0000")) then
    error("NUL cannot be passed in an environment variable")
  else .
  end;

def normalize_init_env:
  if length != 1 or (.[0] | type) != "object" then
    error("Expected one JSON object")
  else
    .[0] | with_entries(validate_env_entry)
  end;

def validation_error:
  if . == "Expected one JSON object" then .
  elif . == "Invalid environment entry" then .
  elif . == "NUL cannot be passed in an environment variable" then .
  else "Unable to validate initialization environment"
  end;

def validate_init_env:
  try {ok: true, value: normalize_init_env}
  catch {ok: false, error: validation_error};

def init_env_exports:
  to_entries[] | "export \(.key)=\(.value | @sh)";
