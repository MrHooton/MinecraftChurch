# ============================================================================
# TASK: Check World Entry (Called when player joins/changes to protected world)
# ============================================================================
two_person_check_world_entry:
  type: task
  definitions: player
  script:
    - define world_name <[player].world.name>
    
    # DEBUG
    - announce "<&7>[DEBUG] Checking world entry for <[player].name> in world '<[world_name]>'" to_console
    
    # Get configuration
    - define protected_worlds <script[two_person_config].data_key[protected_worlds]>
    - define exempt_worlds <script[two_person_config].data_key[exempt_worlds]>
    
    # DEBUG
    - announce "<&7>[DEBUG] Protected worlds: <[protected_worlds]>" to_console
    - announce "<&7>[DEBUG] Exempt worlds: <[exempt_worlds]>" to_console
    
    # Check if world is exempt (no supervision required)
    - if <[exempt_worlds].contains[<[world_name]>]>:
      - announce "<&7>[DEBUG] World is exempt, allowing entry" to_console
      - stop
    
    # Check if this world requires two-person rule
    - if !<[protected_worlds].contains[<[world_name]>]>:
      - announce "<&7>[DEBUG] World not in protected list, allowing entry" to_console
      - stop
    
    # Get player's group
    - define player_group <[player].groups.first.if_null[guest]>
    
    # DEBUG
    - announce "<&7>[DEBUG] Player group: <[player_group]>" to_console
    
    # Get supervisor and child groups from config
    - define supervisor_groups <script[two_person_config].data_key[supervisor_groups]>
    - define child_groups <script[two_person_config].data_key[child_groups]>
    - define min_adults <script[two_person_config].data_key[min_adults]>
    
    # Check if entering player is a child
    - define is_child <[child_groups].contains[<[player_group]>]>
    
    # Only check if player is a child
    - if !<[is_child]>:
      - stop
    
    # Count supervisors in this world
    - define supervisor_count 0
    - foreach <[player].world.players> as:p:
      - define p_group <[p].groups.first.if_null[guest]>
      - if <[supervisor_groups].contains[<[p_group]>]>:
        - if <[p]> != <[player]>:
          - define supervisor_count <[supervisor_count].add[1]>
    
    # RULE: Child entering protected world requires minimum adults
    - if <[supervisor_count]> < <[min_adults]>:
      # VIOLATION: Not enough adult supervision in world
      - narrate "<&c>⚠ SAFEGUARDING: This world requires two-person supervision." targets:<[player]>
      - narrate "<&7>World <&b><[world_name]><&7> requires at least <&b><[min_adults]> supervising adults<&7> (director/observer) when children are present." targets:<[player]>
      - narrate "<&7>Currently in world: <&b><[supervisor_count]> supervisor(s)<&7>." targets:<[player]>
      
      # Send child back to lobby (Minecraft Church world)
      - define lobby_worlds <[exempt_worlds]>
      - if <[lobby_worlds].size> > 0:
        - define lobby_world_name <[lobby_worlds].get[1]>
        - define lobby_world <server.world[<[lobby_world_name]>].if_null[null]>
        - if <[lobby_world]> != null:
          - define spawn_loc <[lobby_world].spawn_location>
          - teleport <[player]> <[spawn_loc]>
        - else:
          - teleport <[player]> <[player].world.spawn_location>
      - else:
        - teleport <[player]> <[player].world.spawn_location>
      
      # Notify admins
      - announce "<&c>[SAFEGUARD] <&b><[player].name><&c> blocked from world <&e><[world_name]><&c>: insufficient supervision (<[supervisor_count]>/<[min_adults]> adults)" to_ops
      
      # Log the event
      - run two_person_log_event def:world_entry_blocked|<[player].name>|entire_world|<[world_name]>|supervisors:<[supervisor_count]>
      
      - stop
    
    # Entry allowed - log it
    - narrate "<&a>✓ Entering supervised world (<[supervisor_count]> adult supervisors present)" targets:<[player]>
    - run two_person_log_event def:world_entry_allowed|<[player].name>|entire_world|<[world_name]>|supervisors:<[supervisor_count]>

# ============================================================================
# TASK: Check Entry (Called when player tries to enter)
# ============================================================================
two_person_check_entry:
  type: task
  definitions: player|region_id|world_name
  script:
    # Get region
    - define region <[player].world.cuboid_region[<[region_id]>].if_null[null]>
    - if <[region]> == null:
      - stop
    
    # Get player's group
    - define player_group <[player].groups.first.if_null[guest]>
    
    # Get supervisor and child groups from config
    - define supervisor_groups <script[two_person_config].data_key[supervisor_groups]>
    - define child_groups <script[two_person_config].data_key[child_groups]>
    - define min_adults <script[two_person_config].data_key[min_adults]>
    
    # Check if entering player is a child
    - define is_child <[child_groups].contains[<[player_group]>]>
    
    # Get all players currently in region (including the one entering)
    - define players_in_region <[region].players>
    
    # Count supervisors and children
    - define supervisor_count 0
    - define child_count 0
    
    - foreach <[players_in_region]> as:p:
      - define p_group <[p].groups.first.if_null[guest]>
      - if <[supervisor_groups].contains[<[p_group]>]>:
        - define supervisor_count <[supervisor_count].add[1]>
      - if <[child_groups].contains[<[p_group]>]>:
        - define child_count <[child_count].add[1]>
    
    # RULE: If a child is entering or already present, require minimum adults
    - if <[child_count]> > 0:
      - if <[supervisor_count]> < <[min_adults]>:
        # VIOLATION: Not enough adult supervision
        - narrate "<&c>⚠ SAFEGUARDING: Two adults required for supervision." targets:<[player]>
        - narrate "<&7>This area requires at least <&b><[min_adults]> supervising adults<&7> (director/observer) when children are present." targets:<[player]>
        - narrate "<&7>Currently in region: <&b><[supervisor_count]> supervisor(s)<&7>, <&b><[child_count]> child(ren)<&7>." targets:<[player]>
        
        # Eject the entering player
        - define spawn_loc <[player].world.spawn_location>
        - teleport <[player]> <[spawn_loc]>
        
        # Notify admins
        - announce "<&c>[SAFEGUARD] <&b><[player].name><&c> blocked from <&e><[region_id]><&c>: insufficient supervision (<[supervisor_count]>/<[min_adults]> adults)" to_ops
        
        # Log the event
        - run two_person_log_event def:entry_blocked|<[player].name>|<[region_id]>|<[world_name]>|supervisors:<[supervisor_count]>,children:<[child_count]>
        
        - stop
    
    # Entry allowed - log it
    - if <[is_child]>:
      - narrate "<&a>✓ Entering supervised area (<[supervisor_count]> adult supervisors present)" targets:<[player]>
      - run two_person_log_event def:entry_allowed|<[player].name>|<[region_id]>|<[world_name]>|supervisors:<[supervisor_count]>,children:<[child_count]>

# ============================================================================
# TASK: Check Exit (Called when player leaves region)
# ============================================================================
two_person_check_exit:
  type: task
  definitions: exiting_player|region_id|world_name
  script:
    # Get region - find world by name
    - define world null
    - foreach <server.worlds> as:w:
      - if <[w].name> == <[world_name]>:
        - define world <[w]>
        - foreach stop
    - if <[world]> == null:
      - stop
    
    - define region <[world].cuboid_region[<[region_id]>].if_null[null]>
    - if <[region]> == null:
      - stop
    
    # Get supervisor and child groups from config
    - define supervisor_groups <script[two_person_config].data_key[supervisor_groups]>
    - define child_groups <script[two_person_config].data_key[child_groups]>
    - define min_adults <script[two_person_config].data_key[min_adults]>
    
    # Get exiting player's group
    - define exiting_group <[exiting_player].groups.first.if_null[guest]>
    - define exiting_was_supervisor <[supervisor_groups].contains[<[exiting_group]>]>
    
    # Only check if a supervisor is leaving
    - if !<[exiting_was_supervisor]>:
      - stop
    
    # Get all players still in region (after exit)
    - define players_in_region <[region].players>
    
    # Count remaining supervisors and children
    - define supervisor_count 0
    - define child_count 0
    - define children_list <list[]>
    
    - foreach <[players_in_region]> as:p:
      - define p_group <[p].groups.first.if_null[guest]>
      - if <[supervisor_groups].contains[<[p_group]>]>:
        - define supervisor_count <[supervisor_count].add[1]>
      - if <[child_groups].contains[<[p_group]>]>:
        - define child_count <[child_count].add[1]>
        - define children_list <[children_list].include[<[p]>]>
    
    # RULE: If children remain but supervision drops below minimum, eject children
    - if <[child_count]> > 0:
      - if <[supervisor_count]> < <[min_adults]>:
        # VIOLATION: Supervision dropped below minimum
        - define spawn_loc <[world].spawn_location>
        
        # Eject all children
        - foreach <[children_list]> as:child:
          - narrate "<&c>⚠ SAFEGUARDING: Adult supervisor left. You are being returned to spawn for safety." targets:<[child]>
          - teleport <[child]> <[spawn_loc]>
        
        # Notify admins
        - announce "<&c>[SAFEGUARD] Supervision dropped in <&e><[region_id]><&c>. Ejected <&b><[child_count]> child(ren)<&c> (only <[supervisor_count]>/<[min_adults]> adults remain)" to_ops
        
        # Log the event
        - run two_person_log_event def:supervision_dropped|<[exiting_player].name>|<[region_id]>|<[world_name]>|supervisors:<[supervisor_count]>,children_ejected:<[child_count]>

