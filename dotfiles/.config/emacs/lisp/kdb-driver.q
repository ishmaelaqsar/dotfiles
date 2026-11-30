/ kdb-driver.q -- the local q that kdb.el starts loads this file.
/ The process holds one handle to a remote kdb server and evaluates the
/ text that Emacs sends. Results print here, at a wide console, so a wide
/ table keeps its columns. The last remote result stays in .kdb.last for local
/ work. kdb.el passes the target, grid, and print settings in environment
/ variables. A file written for kdb.el goes to .kdb.gridDir, with a marker
/ line on stdout that kdb.el detects. A line that holds only "/" opens a
/ block comment in q. Keep text after every comment marker in this file.

system "c 2000 2000";

.kdb.target:`host`port`user`name!getenv each `KDB_HOST`KDB_PORT`KDB_USER`KDB_NAME;
.kdb.gridOn:(enlist "1")~getenv`KDB_GRID;
.kdb.gridDir:$[count d:getenv`KDB_GRID_DIR;d;"/tmp"];
.kdb.gridRows:$[count r:getenv`KDB_GRID_ROWS;"J"$r;5000];
.kdb.style:$[count s:getenv`KDB_STYLE;`$s;`records];
.kdb.rows:$[count r:getenv`KDB_ROWS;"J"$r;10];
.kdb.gridN:0;

/ Open the handle, and load the schema for completion. The old handle closes
/ first, so a reconnect does not leave a connection open on the server. After
/ a failed open, .kdb.h is undefined, which .kdb.handleErr detects. hopen
/ waits 5 seconds for a host that does not answer.
.kdb.connect:{[]
  if[`h in key `.kdb; @[hclose;.kdb.h;::]; delete h from `.kdb];
  .kdb.h:hopen (`$":",":" sv .kdb.target[`host`port`user],enlist "";5000);
  -1 "kdb: connected to ",.kdb.target[`name]," (",.kdb.target[`host],":",.kdb.target[`port],")";
  @[.kdb.schema;::;{-2 "schema: ",x}];
  .kdb.h};

/ Connect, and print a failure as a marker line: kdb.el ends the q banner at
/ this line, as at "kdb: connected".
.kdb.reconnect:{[] @[.kdb.connect;::;{-2 "kdb: connect failed: ",x;}]};

/ Split TEXT into statements, by the same rule as run.sh. A blank line or a
/ /-comment line separates statements, and consecutive lines join.
.kdb.split:{[text]
  lines:"\n" vs text;
  sep:{$[0=count t:x where not x=" ";1b;"/"=first t]} each lines;
  idx:where not sep;
  $[count idx;{" " sv x} each lines (0,where 1<@[deltas idx;0;:;1]) cut idx;()]};

/ Unkey T and turn every column that csv 0: cannot write, a general list
/ other than strings, into its q text.
.kdb.csvable:{[t]
  flip {$[type[x] within 1 19h;x;(0h=type x) and all 10h=type each x;x;.Q.s1 each x]} each flip 0!t};

/ Write T as CSV, up to .kdb.gridRows rows, and print the line that kdb.el
/ detects. kdb.el reads the file, deletes it, and removes the line.
.kdb.grid:{[t]
  .kdb.gridN+:1;
  path:.kdb.gridDir,"/kdb-grid-",string[.z.i],"-",string[.kdb.gridN],".csv";
  hsym[`$path] 0: csv 0: .kdb.csvable (.kdb.gridRows&count t)#t;
  -1 "kdb-grid: ",path," rows=",string count t;};

/ Print T, an unkeyed table, as numbered JSON records with one column per
/ line, so a wide row reads down the page. .j.j writes each value, so a
/ symbol and a string print alike.
.kdb.records:{[t]
  k:.j.j each string cols t;
  v:{.j.j each x} each value flip t;
  w:2+count string count t;
  {[k;v;w;i]
    l:k,'": ",/:v[;i];
    -1 (w$string[i+1],":"),"{";
    -1 ((w+2)#" "),/:(-1_l,\:","),-1#l;
    -1 (w#" "),"}"}[k;v;w] each til count t;}

/ Print R. A table prints its first .kdb.rows rows in .kdb.style, and
/ .kdb.last and the grid keep every row. An empty table prints as a q table,
/ so its columns show.
.kdb.print:{[r]
  if[not .Q.qt r; :show r];
  n:count r; t:(.kdb.rows&n)#r;
  $[(.kdb.style~`records) and n>0; .kdb.records 0!t; show t];
  if[n>.kdb.rows; -1 ".. ",string[n-.kdb.rows]," more rows"];}

/ A handle error means the server closed the connection, after an idle
/ period or a restart, or that no handle was ever opened.
.kdb.handleErr:{[e] any e like/: ("Cannot write to handle*";"*Bad file descriptor*";"close";"*.kdb.h*")};

.kdb.try:{[stmt] @[{(1b;.kdb.h x)};stmt;{(0b;x)}]};

/ Evaluate one statement remotely. On a handle error, open the handle again
/ and run the statement once more. Print the result, or the error, keep a
/ successful result in .kdb.last, and pass a table to the grid.
.kdb.exec:{[stmt]
  res:.kdb.try stmt;
  if[not first res; if[.kdb.handleErr last res;
    -1 "kdb: handle dropped, reconnecting";
    .kdb.reconnect[];
    res:.kdb.try stmt]];
  $[first res;
    [.kdb.last:last res;@[.kdb.print;.kdb.last;{-2 "print: ",x}];if[.kdb.gridOn and .Q.qt .kdb.last;@[.kdb.grid;.kdb.last;{-2 "grid: ",x}]]];
    -2 "ERR: ",last res];};

/ The call is protected, so a fault in this file prints. It does not suspend
/ the local q in its debugger, where every later send would go.
.kdb.run:{[text] @[{.kdb.exec each .kdb.split x;};text;{-2 "kdb: ",x}];};

/ Fetch the table and column names over the handle. Write them one table
/ per line, "table col col ...", and print the marker line.
.kdb.schema:{
  d:.kdb.h "(tables[])!cols each tables[]";
  path:.kdb.gridDir,"/kdb-schema-",string[.z.i],".txt";
  hsym[`$path] 0: {" " sv string x,y}'[key d;value d];
  -1 "kdb-schema: ",path;};

.kdb.reconnect[];
