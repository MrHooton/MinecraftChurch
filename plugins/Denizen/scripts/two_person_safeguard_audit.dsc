# ============================================================================
# TASK: Check Quit (Called when player quits in protected region)
# ============================================================================
two_person_check_quit:
  type: task
  definitions: player_name|region_id|world_name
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
    
    # Get all players still in region (after quit)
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
        # VIOLATION: Player quit caused supervision to drop
        - define spawn_loc <[world].spawn_location>
        
        # Eject all children
        - foreach <[children_list]> as:child:
          - narrate "<&c>⚠ SAFEGUARDING: Adult supervisor disconnected. You are being returned to spawn for safety." targets:<[child]>
          - teleport <[child]> <[spawn_loc]>
        
        # Notify admins
        - announce "<&c>[SAFEGUARD] <&b><[player_name]><&c> quit from <&e><[region_id]><&c>. Ejected <&b><[child_count]> child(ren)<&c> (only <[supervisor_count]>/<[min_adults]> adults remain)" to_ops
        
        # Log the event
        - run two_person_log_event def:supervisor_quit|<[player_name]>|<[region_id]>|<[world_name]>|supervisors:<[supervisor_count]>,children_ejected:<[child_count]>

# ============================================================================
# TASK: Log Safeguarding Events to Database
# ============================================================================
two_person_log_event:
  type: task
  definitions: event_type|player_name|region_id|world_name|details
  script:
    # Check if audit logging is enabled
    - define audit_enabled <script[two_person_config].data_key[audit_logging]>
    - if !<[audit_enabled]>:
      - stop
    
    # Connect to database
    - ~sql id:db_<queue.id> connect:mysql.apexhosting.gdn:3306/apexMC2969109 username:apexMC2969109 password:<secret[mysql_password]>
    - wait 2s
    
    # Escape values for SQL
    - define player_escaped <[player_name].replace[']][\\']>
    # For JSON, escape backslashes and double-quotes, plus SQL single-quote.
    - define region_json <[region_id].replace[\\][\\\\].replace["][\\\"].replace[']][\\']>
    - define world_json <[world_name].replace[\\][\\\\].replace["][\\\"].replace[']][\\']>
    - define details_json <[details].replace[\\][\\\\].replace["][\\\"].replace[']][\\']>
    
    # Insert audit log entry
    # Store valid JSON in audit_log.details (JSON column)
    - define details_obj "{\"region\":\"<[region_json]>\",\"world\":\"<[world_json]>\",\"details\":\"<[details_json]>\"}"
    - define log_query "INSERT INTO audit_log (action_type, target_player, details, created_at) VALUES ('safeguard_<[event_type]>', '<[player_escaped]>', '<[details_obj]>', NOW())"
    - ~sql id:db_<queue.id> "update:<[log_query]>"
    
    - sql disconnect id:db_<queue.id>

# ============================================================================
# COMMAND: /safeguard status [region]
# View current supervision status in protected regions
# ============================================================================
safeguard_status_command:
  type: command
  name: safeguard
  aliases:
    - sg
    - supervision
  description: Check two-person safeguarding status
  usage: /safeguard status [region] | /safeguard list
  permission: minecraftchurch.admin
  script:
    - if <context.args.size> < 1:
      - narrate "<&c>Usage: /safeguard status [region] | /safeguard list"
      - determine cancelled
    
    - define subcommand <context.args.get[1]>
    
    # List all protected regions and worlds
    - if <[subcommand]> == list:
      - narrate "<&e>━━━ Protected Areas (Two-Person Rule) ━━━"
      
      # Show protected worlds (entire worlds requiring supervision)
      - define protected_worlds <script[two_person_config].data_key[protected_worlds]>
      - if <[protected_worlds].size> > 0:
        - narrate "<&a>Protected Worlds (entire world requires supervision):"
        - foreach <[protected_worlds]> as:world_name:
          - narrate "<&7>  - <&b><[world_name]><&7> (entire world)"
        - narrate "<&7>Total: <&b><[protected_worlds].size><&7> world(s)"
      
      # Show specific protected regions
      - define protected_regions <script[two_person_config].data_key[regions]>
      - if <[protected_regions].size> > 0:
        - narrate ""
        - narrate "<&a>Protected Regions (specific areas):"
        - foreach <[protected_regions]> as:region_data:
          - narrate "<&7>  - <&b><[region_data]>"
        - narrate "<&7>Total: <&b><[protected_regions].size><&7> region(s)"
      
      # Show exempt worlds
      - define exempt_worlds <script[two_person_config].data_key[exempt_worlds]>
      - if <[exempt_worlds].size> > 0:
        - narrate ""
        - narrate "<&7>Exempt Worlds (no supervision required):"
        - foreach <[exempt_worlds]> as:world_name:
          - narrate "<&7>  - <&8><[world_name]><&7> (public/lobby)"
      
      - determine cancelled
    
    # Check status of specific region
    - if <[subcommand]> == status:
      - if <context.args.size> < 2:
        - narrate "<&c>Usage: /safeguard status <region>"
        - narrate "<&7>Example: /safeguard status room7"
        - determine cancelled
      
      - define region_id <context.args.get[2]>
      - define world <player.world>
      
      # Get region
      - define region <[world].cuboid_region[<[region_id]>].if_null[null]>
      - if <[region]> == null:
        - narrate "<&c>Region '<[region_id]>' not found in this world!"
        - determine cancelled
      
      # Get config
      - define supervisor_groups <script[two_person_config].data_key[supervisor_groups]>
      - define child_groups <script[two_person_config].data_key[child_groups]>
      - define min_adults <script[two_person_config].data_key[min_adults]>
      
      # Get all players in region
      - define players_in_region <[region].players>
      
      # Count and list supervisors and children
      - define supervisor_count 0
      - define child_count 0
      - define supervisors_list <list[]>
      - define children_list <list[]>
      
      - foreach <[players_in_region]> as:p:
        - define p_group <[p].groups.first.if_null[guest]>
        - if <[supervisor_groups].contains[<[p_group]>]>:
          - define supervisor_count <[supervisor_count].add[1]>
          - define supervisors_list <[supervisors_list].include[<[p].name>_(<[p_group]>)]>
        - if <[child_groups].contains[<[p_group]>]>:
          - define child_count <[child_count].add[1]>
          - define children_list <[children_list].include[<[p].name>]>
      
      # Display status
      - narrate "<&e>━━━ Safeguarding Status: <&b><[region_id]><&e> ━━━"
      - narrate "<&7>World: <&b><[world].name>"
      - narrate "<&7>Minimum adults required: <&b><[min_adults]>"
      - narrate ""
      - narrate "<&7>Current supervision:"
      - narrate "<&7>  Supervisors: <&b><[supervisor_count]><&7> (minimum: <[min_adults]>)"
      - if <[supervisors_list].size> > 0:
        - foreach <[supervisors_list]> as:sup:
          - narrate "<&7>    - <&b><[sup]>"
      - else:
        - narrate "<&7>    - <&8>None"
      
      - narrate "<&7>  Children: <&b><[child_count]>"
      - if <[children_list].size> > 0:
        - foreach <[children_list]> as:kid:
          - narrate "<&7>    - <&b><[kid]>"
      - else:
        - narrate "<&7>    - <&8>None"
      
      - narrate ""
      # Check compliance
      - if <[child_count]> > 0:
        - if <[supervisor_count]> >= <[min_adults]>:
          - narrate "<&a>✓ COMPLIANT: Adequate supervision"
        - else:
          - narrate "<&c>⚠ VIOLATION: Insufficient supervision!"
          - narrate "<&c>  Required: <[min_adults]> supervisors | Present: <[supervisor_count]>"
      - else:
        - narrate "<&7>✓ No children present (supervision not required)"
      
      - determine cancelled
    
    # Unknown subcommand
    - narrate "<&c>Unknown subcommand: <[subcommand]>"
    - narrate "<&7>Available: status, list"
    - determine cancelled

