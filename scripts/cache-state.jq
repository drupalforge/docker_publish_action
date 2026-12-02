def requested_platforms_current($state; $platforms; $hash):
  ($platforms | type == "array")
  and ($platforms | length > 0)
  and all($platforms[];
    . as $platform
    | ($state.platforms[$platform] | type == "object")
    and ($state.platforms[$platform].hash == $hash)
    and (($state.platforms[$platform].image | type) == "string")
    and ($state.platforms[$platform].image | length > 0)
  );

def can_skip_publish($state; $platforms; $hash; $event):
  ($event != "push")
  and requested_platforms_current($state; $platforms; $hash);
