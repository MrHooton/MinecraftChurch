# two_person_safeguard.dsc
# Enforces two-person safeguarding rule in spiritual direction spaces
# Prevents children from being alone with a single adult

# ============================================================================
# CONFIGURATION
# ============================================================================
# Two-person rule can be enforced at REGION level or WORLD level
#
# REGIONS: Specific regions that require supervision
#   Format: world_name:region_name
#   Example: - Minecraft Church:room7
#
# WORLDS: Entire worlds that require supervision (recommended for "most worlds")
#   Format: just the world name
#   Example: - sd
#
two_person_config:
  type: data
  # Specific regions requiring two-person supervision
  regions:
    - Minecraft Church:room7
    - Minecraft_Church:room7
    - sd:sd
    - sd:sd2
    - SD2:sd2
  # Entire worlds requiring two-person supervision (enforced everywhere in world)
  protected_worlds:
    - sd
    - homes
    - sheep
    - village
    - GoodShepherd
  # Worlds that require vetting: ONLY director/observer/child may be present
  # (Children only allowed when supervised per min_adults)
  vetted_only_worlds:
    - sd
  # Worlds where NO supervision required (safe/public areas)
  exempt_worlds:
    - Minecraft Church
    - Minecraft_Church
  # Minimum adults required when children are present
  min_adults: 2
  # Groups that count as "supervising adults"
  supervisor_groups:
    - director
    - observer
  # Groups that count as "children requiring supervision"
  child_groups:
    - child
  # Groups allowed inside vetted worlds (spiritual direction spaces)
  vetted_allowed_groups:
    - director
    - observer
    - child
  # Enable audit logging
  audit_logging: true

# ============================================================================
# FOYER / APPROACH BOUNDARY LAYER (Optional)
# ============================================================================
# This adds a physical "foyer" (approach) area and an inner "denied boundary".
#
# How it works:
# - Admin defines 2 cuboids per world via /sgfoyer:
#   - foyer: where players get greeted/instructed
#   - denied: inner area children may not cross unless supervision is adequate
# - If a child tries to cross into denied cuboid without enough supervisors,
#   they are teleported back to a configured "return" location (usually in foyer).
#
# Locations are stored as server flags:
# - sg_foyer.<world>.foyer_pos1 / foyer_pos2
# - sg_foyer.<world>.denied_pos1 / denied_pos2
# - sg_foyer.<world>.return_loc
# - sg_foyer.<world>.npc_loc (optional)
# - sg_foyer.<world>.sign_loc (optional)
#
# Greeting text is configurable here.
two_person_foyer_config:
  type: data
  enabled: true
  # How often to re-greet a player when re-entering the foyer (per-world).
  greet_cooldown: 2m
  greeting:
    - "<&6>Welcome to the Spiritual Direction foyer."
    - "<&7>For child safety, access beyond this point requires <&b>2 vetted supervisors<&7> (director/observer)."
    - "<&7>If you’re a child, please wait here until supervisors are present."

# ============================================================================
# WORLD SCRIPT - Active Monitoring
# ============================================================================
two_person_safeguard_monitor:
  type: world
  debug: false
  events:
    # NOTE: Region-level monitoring disabled due to Denizen compatibility issues
    # Using world-level monitoring + periodic checks instead
    
    # Monitor world join and teleport (for ejection after entry)
    on player joins:
      - wait 5t
      - run two_person_world_monitor
    
    # Try to intercept mvtp command
    on mvtp command:
      - announce "<&7>[DEBUG] MVTP command detected from <player.name>" to_console
      - if <context.args.size> < 1:
        - stop
      - define target_world <context.args.get[1]>
      - announce "<&7>[DEBUG] Target world: <[target_world]>" to_console
      
      # Check if target world is protected
      - define protected_worlds <script[two_person_config].data_key[protected_worlds]>
      - define vetted_only_worlds <script[two_person_config].data_key[vetted_only_worlds]>
      - if !<[protected_worlds].contains[<[target_world]>]>:
        - announce "<&7>[DEBUG] World not protected, allowing" to_console
        - stop
      
      # Get player's group from database
      - ~sql id:db_<queue.id> connect:mysql.apexhosting.gdn:3306/apexMC2969109 username:apexMC2969109 password:<secret[mysql_password]>
      - wait 1t
      - define player_name <player.name>
      - define perm_query "SELECT permission_level FROM known_players WHERE player_name='<[player_name]>' LIMIT 1"
      - ~sql id:db_<queue.id> "query:<[perm_query]>" save:perm_result
      - define perm_rows <entry[perm_result].result_map>
      - define player_group guest
      - if <[perm_rows].size> > 0:
        - define player_group <[perm_rows].get[1].get[permission_level].if_null[guest]>
      - sql disconnect id:db_<queue.id>
      
      - announce "<&7>[DEBUG] Player group: <[player_group]>" to_console

      # If this is a vetted-only world, block non-vetted roles from entering at all.
      - if <[vetted_only_worlds].contains[<[target_world]>]>:
        - define vetted_allowed <script[two_person_config].data_key[vetted_allowed_groups]>
        - if !<[vetted_allowed].contains[<[player_group]>]>:
          - determine passively cancelled
          - narrate "<&c>Access Denied"
          - narrate "<&7>This spiritual direction world is restricted to <&b>director<&7>/<&b>observer<&7> (vetted staff) and supervised <&b>children<&7>."
          - announce "<&7>[DEBUG] Command BLOCKED (non-vetted role '<[player_group]>')" to_console
          - stop
      
      # Check if player is a child
      - define child_groups <script[two_person_config].data_key[child_groups]>
      - if !<[child_groups].contains[<[player_group]>]>:
        - announce "<&7>[DEBUG] Player is not a child, allowing" to_console
        - stop
      
      # Player is a child trying to enter protected world - count supervisors
      - announce "<&7>[DEBUG] Child attempting protected world, checking supervisors..." to_console
      - define supervisor_count 0
      - define supervisor_groups <script[two_person_config].data_key[supervisor_groups]>
      - define min_adults <script[two_person_config].data_key[min_adults]>
      
      # Find target world
      - define target_world_obj null
      - foreach <server.worlds> as:w:
        - if <[w].name> == <[target_world]>:
          - define target_world_obj <[w]>
          - foreach stop
      
      - if <[target_world_obj]> == null:
        - announce "<&7>[DEBUG] Target world not found" to_console
        - stop
      
      # Count supervisors in target world
      - ~sql id:db_<queue.id> connect:mysql.apexhosting.gdn:3306/apexMC2969109 username:apexMC2969109 password:<secret[mysql_password]>
      - wait 1t
      - foreach <[target_world_obj].players> as:p:
        - define p_name <[p].name>
        - define p_query "SELECT permission_level FROM known_players WHERE player_name='<[p_name]>' LIMIT 1"
        - ~sql id:db_<queue.id> "query:<[p_query]>" save:p_result
        - define p_rows <entry[p_result].result_map>
        - if <[p_rows].size> > 0:
          - define p_group <[p_rows].get[1].get[permission_level].if_null[guest]>
          - if <[supervisor_groups].contains[<[p_group]>]>:
            - define supervisor_count <[supervisor_count].add[1]>
      - sql disconnect id:db_<queue.id>
      
      - announce "<&7>[DEBUG] Supervisor count in target: <[supervisor_count]>" to_console
      
      # Check if adequate supervision
      - if <[supervisor_count]> < <[min_adults]>:
        # Block the teleport
        - determine passively cancelled
        - narrate "<&c>⚠ SAFEGUARDING: Access Denied"
        - narrate "<&7>World <&b><[target_world]><&7> requires <&b><[min_adults]> supervising adults<&7> (director/observer) for child access."
        - narrate "<&7>Currently present: <&b><[supervisor_count]> supervisor(s)<&7>."
        - narrate "<&7>Please wait for adequate supervision before entering."
        - announce "<&7>[DEBUG] Command BLOCKED due to insufficient supervision" to_console
      - else:
        - announce "<&7>[DEBUG] Adequate supervision, allowing teleport" to_console
    
    # Start background monitor when server starts
    on server start:
      - run safeguard_background_monitor
    
    # Monitor when players quit (could leave children unsupervised)
    on player quits:
      - wait 1t
      - run two_person_world_monitor
      - foreach <script[two_person_config].data_key[regions]> as:region_data:
        - define parts <[region_data].split[:]>
        - define world_name <[parts].get[1]>
        - define region_id <[parts].get[2]>
        
        # Check if quitting player was in a protected region
        - if <player.world.name> == <[world_name]>:
          - define region <player.world.cuboid_region[<[region_id]>].if_null[null]>
          - if <[region]> != null:
            - if <[region].contains[<player.location>]>:
              # Player was in protected region, check remaining supervision
              - wait 1t
              - run two_person_check_quit def:<player.name>|<[region_id]>|<[world_name]>

    # ------------------------------------------------------------------------
    # FOYER / APPROACH GREETING + DENIED BOUNDARY ENFORCEMENT (movement-based)
    # ------------------------------------------------------------------------
    # Notes:
    # - This is independent of WorldGuard and works via cuboid containment checks.
    # - To configure, use /sgfoyer in-game (admin-only).
    # NOTE: Denizen 1.3.x does not have "on player moves".
    # Use "walks" but do NOT rely on context.from/context.to (varies by version).
    on player walks:
      - if !<script[two_person_foyer_config].data_key[enabled].if_null[false]>:
        - stop
      - define world_name <player.world.name>
      # Throttle: movement event can fire very frequently
      - if <player.has_flag[sg_foyer_move_throttle_<[world_name]>]>:
        - stop
      - flag player sg_foyer_move_throttle_<[world_name]> expire:5t
      - if !<server.has_flag[sg_foyer.<[world_name]>.foyer_pos1]>:
        - stop
      - if !<server.has_flag[sg_foyer.<[world_name]>.foyer_pos2]>:
        - stop
      - if !<server.has_flag[sg_foyer.<[world_name]>.denied_pos1]>:
        - stop
      - if !<server.has_flag[sg_foyer.<[world_name]>.denied_pos2]>:
        - stop
      - if !<server.has_flag[sg_foyer.<[world_name]>.return_loc]>:
        - stop
      - run two_person_foyer_walk_check def:<player>|<[world_name]>

    # Keep world and foyer checks in one event; duplicate YAML keys overwrite.
    on player teleports:
      - wait 2t
      - run two_person_world_monitor
      - if !<script[two_person_foyer_config].data_key[enabled].if_null[false]>:
        - stop
      - define world_name <player.world.name>
      - if !<server.has_flag[sg_foyer.<[world_name]>.foyer_pos1]>:
        - stop
      - if !<server.has_flag[sg_foyer.<[world_name]>.foyer_pos2]>:
        - stop
      - if !<server.has_flag[sg_foyer.<[world_name]>.denied_pos1]>:
        - stop
      - if !<server.has_flag[sg_foyer.<[world_name]>.denied_pos2]>:
        - stop
      - if !<server.has_flag[sg_foyer.<[world_name]>.return_loc]>:
        - stop
      - run two_person_foyer_walk_check def:<player>|<[world_name]>

    # Optional: right-click NPC near the configured npc_loc to repeat the greeting
    on player right clicks npc:
      - if !<script[two_person_foyer_config].data_key[enabled].if_null[false]>:
        - stop
      - define world_name <player.world.name>
      - if !<server.has_flag[sg_foyer.<[world_name]>.npc_loc]>:
        - stop
      - define npc_loc <server.flag[sg_foyer.<[world_name]>.npc_loc]>
      - if <player.location.distance[<[npc_loc]>]> > 4:
        - stop
      - foreach <script[two_person_foyer_config].data_key[greeting].if_null[<list[]>]> as:line:
        - narrate "<[line]>" targets:<player>

