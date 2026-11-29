include "init-env";

def rejects: try (normalize_init_env | false) catch true;

[
  ([{}] | normalize_init_env == {}),
  ([{"EMPTY": "", "SINGLE": " { \"a\": 1 } ", "EQUALS": "a=b"}]
    | normalize_init_env == {"EMPTY": "", "SINGLE": " { \"a\": 1 } ", "EQUALS": "a=b"}),
  ([{"AUTH": "{\r\n  \"token\": \"a=b\",\n  \"nested\": [1, 2]\n}"}]
    | normalize_init_env == {"AUTH": "{\r\n  \"token\": \"a=b\",\n  \"nested\": [1, 2]\n}"}),
  ([{"VALUE": "\"line\\ninside\"\n"}]
    | normalize_init_env == {"VALUE": "\"line\\ninside\"\n"}),
  ([{"VALUE": "not\njson"}] | normalize_init_env == {"VALUE": "not\njson"}),
  ([{"COMPOSER_AUTH": null, "DP_AI_VIRTUAL_KEY": "", "SITE_NAME": "Meridian Charter School"}]
    | normalize_init_env == {"DP_AI_VIRTUAL_KEY": "", "SITE_NAME": "Meridian Charter School"}),
  ([{"COMPOSER_AUTH": null}] | normalize_init_env | has("COMPOSER_AUTH") | not),
  ("\"bad\\u0000value\"" | fromjson == "bad\u0000value"),
  ([{"VALUE": "bad\u0000value"}] | rejects),
  ([{"BAD-NAME": "value"}] | rejects),
  ([{"BAD-NAME": null}] | rejects),
  ([{"VALUE": 1}] | rejects),
  ([[]] | rejects),
  ([{}, {}] | rejects),
  ([] | rejects),
  ([{"VALUE": "bad\u0000value"}] | validate_init_env == {"ok": false, "error": "NUL cannot be passed in an environment variable"}),
  ([{"BAD-NAME": "value"}] | validate_init_env == {"ok": false, "error": "Invalid environment entry"}),
  ([[]] | validate_init_env == {"ok": false, "error": "Expected one JSON object"}),
  ([{"VALUE": "secret"}] | validate_init_env == {"ok": true, "value": {"VALUE": "secret"}})
] | all
