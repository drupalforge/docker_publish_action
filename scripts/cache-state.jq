def platform_cache_hit($state; $platform; $commit):
  ($state | type == "object")
  and ($state.platforms | type == "object")
  and ($state.platforms[$platform] | type == "object")
  and ($state.platforms[$platform].commit == $commit)
  and (($state.platforms[$platform].hash | type) == "string")
  and (($state.platforms[$platform].image | type) == "string")
  and ($state.platforms[$platform].image | length > 0);

def platform_hash_current($state; $platform; $hash):
  ($state | type == "object")
  and ($state.platforms | type == "object")
  and ($state.platforms[$platform] | type == "object")
  and ($state.platforms[$platform].hash == $hash)
  and (($state.platforms[$platform].image | type) == "string")
  and ($state.platforms[$platform].image | length > 0);
