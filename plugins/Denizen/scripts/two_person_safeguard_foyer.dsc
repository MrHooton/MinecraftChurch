# ============================================================================
# TASK: Enforce Denied Boundary (bounce child back if supervision insufficient)
# ============================================================================
two_person_foyer_enforce_denied:
  type: task
  definitions: player|world_name|return_loc
  script:
    # Determine player's group from database (consistent with other safeguards).
    - ~sql id:db_<queue.id> connect:mysql.apexhosting.gdn:3306/apexMC2969109 username:apexMC2969109 password:<secret[mysql_password]>
    - wait 1t
    - define player_name <[player].name>
    - define perm_query "SELECT permission_level FROM known_players WHERE player_name='<[player_name]>' LIMIT 1"
    - ~sql id:db_<queue.id> "query:<[perm_query]>" save:perm_result
    - define perm_rows <entry[perm_result].result_map>
    - define player_group guest
    - if <[perm_rows].size> > 0:
      - define player_group <[perm_rows].get[1].get[permission_level].if_null[guest]>
    - sql disconnect id:db_<queue.id>

    # Only enforce for children
    - define child_groups <script[two_person_config].data_key[child_groups]>
    - if !<[child_groups].contains[<[player_group]>]>:
      - stop

    # Count supervisors present in this world (DB-backed like other checks)
    - define supervisor_groups <script[two_person_config].data_key[supervisor_groups]>
    - define min_adults <script[two_person_config].data_key[min_adults]>
    - define supervisor_count 0

    - ~sql id:db_<queue.id> connect:mysql.apexhosting.gdn:3306/apexMC2969109 username:apexMC2969109 password:<secret[mysql_password]>
    - wait 1t
    - foreach <[player].world.players> as:p:
      - define p_name <[p].name>
      - define p_query "SELECT permission_level FROM known_players WHERE player_name='<[p_name]>' LIMIT 1"
      - ~sql id:db_<queue.id> "query:<[p_query]>" save:p_result
      - define p_rows <entry[p_result].result_map>
      - if <[p_rows].size> > 0:
        - define p_group <[p_rows].get[1].get[permission_level].if_null[guest]>
        - if <[supervisor_groups].contains[<[p_group]>]>:
          - define supervisor_count <[supervisor_count].add[1]>
    - sql disconnect id:db_<queue.id>

    - if <[supervisor_count]> < <[min_adults]>:
      - narrate "<&c>⚠ SAFEGUARDING: Access Denied" targets:<[player]>
      - narrate "<&7>This area requires <&b><[min_adults]> supervising adults<&7> (director/observer) when children are present." targets:<[player]>
      - narrate "<&7>Currently present in world: <&b><[supervisor_count]> supervisor(s)<&7>." targets:<[player]>
      - narrate "<&7>Please wait in the foyer." targets:<[player]>
      - flag <[player]> sg_foyer_bounce_cooldown_<[world_name]> expire:2s
      - teleport <[player]> <[return_loc]>
      - run two_person_log_event def:foyer_denied_boundary_blocked|<[player].name>|denied_boundary|<[world_name]>|supervisors:<[supervisor_count]>

# ============================================================================
# COMMAND: /sgfoyer ...
# Configure foyer/denied boundary locations per-world (admin-only).
# ============================================================================
sgfoyer_command:
  type: command
  name: sgfoyer
  aliases:
    - safeguardfoyer
  description: Configure the safeguarding foyer/denied boundary for the current world
  usage: /sgfoyer show | /sgfoyer test | /sgfoyer run | /sgfoyer set (foyer|denied) (pos1|pos2) | /sgfoyer set return|npc|sign | /sgfoyer clear (foyer|denied|return|npc|sign|all)
  permission: minecraftchurch.admin
  script:
    - define world_name <player.world.name>
    - if <context.args.size> < 1:
      - narrate "<&c>Usage: /sgfoyer show | /sgfoyer test | /sgfoyer run | /sgfoyer set (foyer|denied) (pos1|pos2) | /sgfoyer set return|npc|sign | /sgfoyer clear (foyer|denied|return|npc|sign|all)"
      - determine cancelled

    - define sub <context.args.get[1].to_lowercase>
    - if <[sub]> == show:
      - narrate "<&e>━━━ Safeguard Foyer Config: <&b><[world_name]><&e> ━━━"
      - narrate "<&7>foyer_pos1: <&b><server.flag[sg_foyer.<[world_name]>.foyer_pos1].if_null[<none>]>"
      - narrate "<&7>foyer_pos2: <&b><server.flag[sg_foyer.<[world_name]>.foyer_pos2].if_null[<none>]>"
      - narrate "<&7>denied_pos1: <&b><server.flag[sg_foyer.<[world_name]>.denied_pos1].if_null[<none>]>"
      - narrate "<&7>denied_pos2: <&b><server.flag[sg_foyer.<[world_name]>.denied_pos2].if_null[<none>]>"
      - narrate "<&7>return_loc: <&b><server.flag[sg_foyer.<[world_name]>.return_loc].if_null[<none>]>"
      - narrate "<&7>npc_loc: <&b><server.flag[sg_foyer.<[world_name]>.npc_loc].if_null[<none>]>"
      - narrate "<&7>sign_loc: <&b><server.flag[sg_foyer.<[world_name]>.sign_loc].if_null[<none>]>"
      - determine cancelled

    - if <[sub]> == test:
      - define foyer_pos1 <server.flag[sg_foyer.<[world_name]>.foyer_pos1].if_null[null]>
      - define foyer_pos2 <server.flag[sg_foyer.<[world_name]>.foyer_pos2].if_null[null]>
      - define denied_pos1 <server.flag[sg_foyer.<[world_name]>.denied_pos1].if_null[null]>
      - define denied_pos2 <server.flag[sg_foyer.<[world_name]>.denied_pos2].if_null[null]>
      - if <[foyer_pos1]> == null || <[foyer_pos2]> == null || <[denied_pos1]> == null || <[denied_pos2]> == null:
        - narrate "<&c>Foyer/Denied cuboids not fully set. Use /sgfoyer show"
        - determine cancelled
      - define foyer_cuboid <cuboid[<[foyer_pos1]>|<[foyer_pos2]>]>
      - define denied_cuboid <cuboid[<[denied_pos1]>|<[denied_pos2]>]>
      - define in_foyer <[foyer_cuboid].contains[<player.location>]>
      - define in_denied <[denied_cuboid].contains[<player.location>]>
      - define min_adults <script[two_person_config].data_key[min_adults]>
      - define child_groups <script[two_person_config].data_key[child_groups]>

      # Pull your group from DB (matches enforcement logic)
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
      - define is_child <[child_groups].contains[<[player_group]>]>
      - define would_block <element[<[is_child]>].and[<[in_denied]>]>

      - narrate "<&e>━━━ sgfoyer test: <&b><[world_name]><&e> ━━━"
      - narrate "<&7>Player loc: <&b><player.location>"
      - narrate "<&7>Your group (DB): <&b><[player_group]>"
      - narrate "<&7>Inside foyer: <&b><[in_foyer]>"
      - narrate "<&7>Inside denied: <&b><[in_denied]>"
      - narrate "<&7>Would be blocked in denied: <&b><[would_block]>"
      - if <server.has_flag[sg_foyer.<[world_name]>.sign_loc]>:
        - define sign_loc <server.flag[sg_foyer.<[world_name]>.sign_loc]>
        - narrate "<&7>Distance to sign_loc: <&b><player.location.distance[<[sign_loc]>].round_to[0.01]>"
      - else:
        - narrate "<&7>Distance to sign_loc: <&8>(not set)"
      - determine cancelled

    - if <[sub]> == run:
      - run two_person_foyer_walk_check def:<player>|<[world_name]>
      - narrate "<&a>✓ Ran foyer check for your current location."
      - determine cancelled

    # Clear stored locations (server flags) for this world
    - if <[sub]> == clear:
      - if <context.args.size> < 2:
        - narrate "<&c>Usage: /sgfoyer clear (foyer|denied|return|npc|sign|all)"
        - determine cancelled
      - define what <context.args.get[2].to_lowercase>
      - if <[what]> == all:
        - flag server sg_foyer.<[world_name]>.foyer_pos1:!
        - flag server sg_foyer.<[world_name]>.foyer_pos2:!
        - flag server sg_foyer.<[world_name]>.denied_pos1:!
        - flag server sg_foyer.<[world_name]>.denied_pos2:!
        - flag server sg_foyer.<[world_name]>.return_loc:!
        - flag server sg_foyer.<[world_name]>.npc_loc:!
        - flag server sg_foyer.<[world_name]>.sign_loc:!
        - narrate "<&a>✓ Cleared ALL foyer settings for <&b><[world_name]>"
        - determine cancelled
      - if <[what]> == foyer:
        - flag server sg_foyer.<[world_name]>.foyer_pos1:!
        - flag server sg_foyer.<[world_name]>.foyer_pos2:!
        - narrate "<&a>✓ Cleared foyer_pos1/foyer_pos2 for <&b><[world_name]>"
        - determine cancelled
      - if <[what]> == denied:
        - flag server sg_foyer.<[world_name]>.denied_pos1:!
        - flag server sg_foyer.<[world_name]>.denied_pos2:!
        - narrate "<&a>✓ Cleared denied_pos1/denied_pos2 for <&b><[world_name]>"
        - determine cancelled
      - if <[what]> == return:
        - flag server sg_foyer.<[world_name]>.return_loc:!
        - narrate "<&a>✓ Cleared return_loc for <&b><[world_name]>"
        - determine cancelled
      - if <[what]> == npc:
        - flag server sg_foyer.<[world_name]>.npc_loc:!
        - narrate "<&a>✓ Cleared npc_loc for <&b><[world_name]>"
        - determine cancelled
      - if <[what]> == sign:
        - flag server sg_foyer.<[world_name]>.sign_loc:!
        - narrate "<&a>✓ Cleared sign_loc for <&b><[world_name]>"
        - determine cancelled
      - narrate "<&c>Usage: /sgfoyer clear (foyer|denied|return|npc|sign|all)"
      - determine cancelled

    - if <[sub]> != set:
      - narrate "<&c>Unknown subcommand. Try: /sgfoyer show | /sgfoyer set ... | /sgfoyer clear ..."
      - determine cancelled

    - if <context.args.size> < 2:
      - narrate "<&c>Usage: /sgfoyer set (foyer|denied) (pos1|pos2) | /sgfoyer set return | /sgfoyer set npc | /sgfoyer set sign"
      - determine cancelled

    - define what <context.args.get[2].to_lowercase>
    - if <[what]> == return:
      - flag server sg_foyer.<[world_name]>.return_loc:<player.location>
      - narrate "<&a>✓ Set return_loc for <&b><[world_name]><&a> to <&b><player.location>"
      - determine cancelled
    - if <[what]> == npc:
      - flag server sg_foyer.<[world_name]>.npc_loc:<player.location>
      - narrate "<&a>✓ Set npc_loc for <&b><[world_name]><&a> to <&b><player.location>"
      - determine cancelled
    - if <[what]> == sign:
      - flag server sg_foyer.<[world_name]>.sign_loc:<player.location>
      - narrate "<&a>✓ Set sign_loc for <&b><[world_name]><&a> to <&b><player.location>"
      - determine cancelled

    - if <context.args.size> < 3:
      - narrate "<&c>Usage: /sgfoyer set (foyer|denied) (pos1|pos2)"
      - determine cancelled

    - define which <context.args.get[3].to_lowercase>
    - if <[what]> == foyer:
      - if <[which]> == pos1:
        - flag server sg_foyer.<[world_name]>.foyer_pos1:<player.location>
        - narrate "<&a>✓ Set foyer_pos1 for <&b><[world_name]><&a> to <&b><player.location>"
        - determine cancelled
      - else if <[which]> == pos2:
        - flag server sg_foyer.<[world_name]>.foyer_pos2:<player.location>
        - narrate "<&a>✓ Set foyer_pos2 for <&b><[world_name]><&a> to <&b><player.location>"
        - determine cancelled
      - else:
        - narrate "<&c>Usage: /sgfoyer set foyer (pos1|pos2)"
        - determine cancelled
    - else if <[what]> == denied:
      - if <[which]> == pos1:
        - flag server sg_foyer.<[world_name]>.denied_pos1:<player.location>
        - narrate "<&a>✓ Set denied_pos1 for <&b><[world_name]><&a> to <&b><player.location>"
        - determine cancelled
      - else if <[which]> == pos2:
        - flag server sg_foyer.<[world_name]>.denied_pos2:<player.location>
        - narrate "<&a>✓ Set denied_pos2 for <&b><[world_name]><&a> to <&b><player.location>"
        - determine cancelled
      - else:
        - narrate "<&c>Usage: /sgfoyer set denied (pos1|pos2)"
        - determine cancelled
    - else:
      - narrate "<&c>Usage: /sgfoyer set (foyer|denied) (pos1|pos2) | /sgfoyer set return"
      - determine cancelled

