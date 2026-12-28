mcchurch_sql_connect:
  type: command
  name: mcconnect
  description: "Connect to MySQL for mcchurch"
  usage: /mcconnect

  script:
    - announce to_console "[mcchurch] Trying to connect SQL 'mcchurch'..."

    - ~sql id:mcchurch connect:mysql.apexhosting.gdn:3306/apexMC2969109 username:apexMC2969109 password:<secret[mysql_password]>

    - if <entry[conn].error||null> != null:
      - announce to_console "[mcchurch] SQL CONNECT ERROR: <entry[conn].error>"
      - narrate "SQL CONNECT ERROR: <entry[conn].error>"
      - stop

    - announce to_console "[mcchurch] SQL connect OK for 'mcchurch'"
    - narrate "SQL connection 'mcchurch' OK."

# Test inserts retired; do not add synthetic verification requests on production.
