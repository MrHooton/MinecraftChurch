# ============================================================================
# TASK: Background Monitor (runs continuously in a loop)
# ============================================================================
safeguard_background_monitor:
  type: task
  debug: false
  script:
    - announce "<&a>[SAFEGUARD] Starting background monitor (checks every 30 seconds)" to_console
    - while true:
      - run two_person_world_monitor
      - wait 30s

# ============================================================================
# TASK: Foyer Move Check (greeting + denied boundary enforcement)
# ============================================================================
two_person_foyer_walk_check:
  type: task
  debug: false
  definitions: player|world_name
  script:
    - define to_loc <[player].location>
    - define from_loc <[player].flag[sg_foyer_last_loc_<[world_name]>].if_null[<[to_loc]>]>
    - flag <[player]> sg_foyer_last_loc_<[world_name]>:<[to_loc]>
    - define foyer_pos1 <server.flag[sg_foyer.<[world_name]>.foyer_pos1]>
    - define foyer_pos2 <server.flag[sg_foyer.<[world_name]>.foyer_pos2]>
    - define denied_pos1 <server.flag[sg_foyer.<[world_name]>.denied_pos1]>
    - define denied_pos2 <server.flag[sg_foyer.<[world_name]>.denied_pos2]>
    - define return_loc <server.flag[sg_foyer.<[world_name]>.return_loc]>
    - define foyer_cuboid <cuboid[<[foyer_pos1]>|<[foyer_pos2]>]>
    - define denied_cuboid <cuboid[<[denied_pos1]>|<[denied_pos2]>]>

    # Anti-loop: if we just bounced them, don't immediately re-process.
    - if <[player].has_flag[sg_foyer_bounce_cooldown_<[world_name]>]>:
      - stop

    # Optional: sign warning when approaching the boundary (acts like an in-game sign prompt)
    - if <server.has_flag[sg_foyer.<[world_name]>.sign_loc]>:
      - define sign_loc <server.flag[sg_foyer.<[world_name]>.sign_loc]>
      - if <[to_loc].distance[<[sign_loc]>]> <= 6 && !<[player].has_flag[sg_foyer_sign_warned_<[world_name]>]>:
        - narrate "<&e>Notice: <&7>Restricted area ahead." targets:<[player]>
        - narrate "<&7>Children may only proceed with <&b><script[two_person_config].data_key[min_adults]><&7> supervisors (director/observer)." targets:<[player]>
        - flag <[player]> sg_foyer_sign_warned_<[world_name]> expire:30s

    # Greeting when entering foyer cuboid
    - if <[foyer_cuboid].contains[<[to_loc]>]> && !<[foyer_cuboid].contains[<[from_loc]>]>:
      - define greet_cd <script[two_person_foyer_config].data_key[greet_cooldown].if_null[2m]>
      - if !<[player].has_flag[sg_foyer_greeted_<[world_name]>]>:
        - foreach <script[two_person_foyer_config].data_key[greeting].if_null[<list[]>]> as:line:
          - narrate "<[line]>" targets:<[player]>
        - flag <[player]> sg_foyer_greeted_<[world_name]> expire:<[greet_cd]>

    # Denied boundary enforcement (only when crossing INTO denied cuboid)
    - if <[denied_cuboid].contains[<[to_loc]>]> && !<[denied_cuboid].contains[<[from_loc]>]>:
      - run two_person_foyer_enforce_denied def:<[player]>|<[world_name]>|<[return_loc]>

    # Safety net: if already inside denied, enforce as well (throttled).
    # This covers cases where the last-loc flag hasn't been set yet or a player logs in/teleports inside.
    - if <[denied_cuboid].contains[<[to_loc]>]>:
      - if <[player].has_flag[sg_foyer_denied_enforce_throttle_<[world_name]>]>:
        - stop
      - flag <[player]> sg_foyer_denied_enforce_throttle_<[world_name]> expire:20t
      - run two_person_foyer_enforce_denied def:<[player]>|<[world_name]>|<[return_loc]>

# ============================================================================
# TASK: Continuous World Monitor (background check every 30 seconds)
# ============================================================================
two_person_world_monitor:
  type: task
  debug: false
  script:
    - announce "[SAFEGUARD] World monitor pass started." to_console
    # Load all seven configuration values before checking the protected worlds.
    - define protected_worlds <script[two_person_config].data_key[protected_worlds]>
    - define supervisor_groups <script[two_person_config].data_key[supervisor_groups]>
    - define child_groups <script[two_person_config].data_key[child_groups]>
    - define min_adults <script[two_person_config].data_key[min_adults]>
    - define exempt_worlds <script[two_person_config].data_key[exempt_worlds]>
    - define vetted_only_worlds <script[two_person_config].data_key[vetted_only_worlds]>
    - define vetted_allowed_groups <script[two_person_config].data_key[vetted_allowed_groups]>
    - announce "[SAFEGUARD] World monitor configuration loaded: min_adults=<[min_adults]>, protected_worlds=<[protected_worlds].size>." to_console
    
    # Check each protected world
    - foreach <[protected_worlds]> as:world_name:
      # Find world by iterating through server.worlds and matching name
      - define world null
      - foreach <server.worlds> as:w:
        - if <[w].name> == <[world_name]>:
          - define world <[w]>
          - announce "<&7>[DEBUG] Found world: <[world_name]>" to_console
          - foreach stop
      - if <[world]> == null:
        - announce "<&7>[DEBUG] World <[world_name]> not found, skipping" to_console
        - foreach next
      
      # Count supervisors and children in this world
      - define supervisor_count 0
      - define children_list <list[]>
      - define nonvetted_list <list[]>
      
      # Skip if no players in world
      - if <[world].players.size> == 0:
        - foreach next
      
      - announce "<&7>[DEBUG] Checking players in world <[world_name]> (<[world].players.size> player(s))" to_console
      
      # Connect to database to get player groups (Vault not available)
      - ~sql id:db_<queue.id> connect:mysql.apexhosting.gdn:3306/apexMC2969109 username:apexMC2969109 password:<secret[mysql_password]>
      - wait 1t
      
      - foreach <[world].players> as:p:
        # Get player's permission_level from database
        - define player_name <[p].name>
        - define perm_query "SELECT permission_level FROM known_players WHERE player_name='<[player_name]>' LIMIT 1"
        - ~sql id:db_<queue.id> "query:<[perm_query]>" save:perm_result
        - define perm_rows <entry[perm_result].result_map>
        - define p_group guest
        - if <[perm_rows].size> > 0:
          - define p_group <[perm_rows].get[1].get[permission_level].if_null[guest]>
        
        - if <[supervisor_groups].contains[<[p_group]>]>:
          - define supervisor_count <[supervisor_count].add[1]>
        - if <[child_groups].contains[<[p_group]>]>:
          - define children_list <[children_list].include[<[p]>]>
        # Vetted-only enforcement: kick out anyone not in allowed groups
        - if <[vetted_only_worlds].contains[<[world_name]>]>:
          - if !<[vetted_allowed_groups].contains[<[p_group]>]>:
            - define nonvetted_list <[nonvetted_list].include[<[p]>]>
      
      - sql disconnect id:db_<queue.id>

      # If this is a vetted-only world and any non-vetted players are present, eject them immediately
      - if <[vetted_only_worlds].contains[<[world_name]>]>:
        - if <[nonvetted_list].size> > 0:
          - define lobby_world_name <[exempt_worlds].get[1].if_null[world]>
          - define lobby_world <server.worlds.first>
          - foreach <server.worlds> as:w:
            - if <[w].name> == <[lobby_world_name]>:
              - define lobby_world <[w]>
              - foreach stop
          - define spawn_loc <[lobby_world].spawn_location>
          - foreach <[nonvetted_list]> as:nv:
            - narrate "<&c>⚠ Access Restricted" targets:<[nv]>
            - narrate "<&7>This spiritual direction world is restricted to vetted roles (director/observer) and supervised children." targets:<[nv]>
            - teleport <[nv]> <[spawn_loc]>
          - announce "<&c>[SAFEGUARD] Ejected <&b><[nonvetted_list].size><&c> non-vetted player(s) from vetted world <&e><[world_name]><&c>." to_ops
          - run two_person_log_event def:vetted_world_access_denied|nonvetted_present|entire_world|<[world_name]>|count:<[nonvetted_list].size>
      
      # If children present but insufficient supervision, eject them
      - if <[children_list].size> > 0:
        - if <[supervisor_count]> < <[min_adults]>:
          # VIOLATION: Children in world without adequate supervision
          - announce "<&c>[SAFEGUARD] World <&e><[world_name]><&c> has <&b><[children_list].size> child(ren)<&c> but only <&b><[supervisor_count]>/<[min_adults]> supervisor(s)<&c>. Ejecting children..." to_console
          
          # Find lobby world to send children to
          - define lobby_world_name <[exempt_worlds].get[1].if_null[world]>
          - define lobby_world <server.worlds.first>
          - foreach <server.worlds> as:w:
            - if <[w].name> == <[lobby_world_name]>:
              - define lobby_world <[w]>
              - foreach stop
          - define spawn_loc <[lobby_world].spawn_location>
          
          # Eject each child
          - foreach <[children_list]> as:child:
            - narrate "<&c>⚠ SAFEGUARDING: Insufficient supervision in this world. Returning you to lobby." targets:<[child]>
            - teleport <[child]> <[spawn_loc]>
          
          # Notify admins
          - announce "<&c>[SAFEGUARD] Ejected <&b><[children_list].size> child(ren)<&c> from world <&e><[world_name]><&c> (only <[supervisor_count]>/<[min_adults]> supervisors)" to_ops
          
          # Log event
          - run two_person_log_event def:world_supervision_check_failed|multiple_children|entire_world|<[world_name]>|supervisors:<[supervisor_count]>,children_ejected:<[children_list].size>

    # Diagnostic: reaching this line confirms the monitor did not stop after configuration.
    - announce "[SAFEGUARD] World monitor pass reached end." to_console

