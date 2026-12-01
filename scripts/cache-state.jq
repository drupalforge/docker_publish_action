def cache_state_current($state; $platforms; $hash):
  ($state | type == "object")
  and ($state.platforms == $platforms)
  and ($state.hashes | type == "object")
  and ($platforms | length > 0)
  and all($platforms[]; . as $platform | $state.hashes[$platform] == $hash);
