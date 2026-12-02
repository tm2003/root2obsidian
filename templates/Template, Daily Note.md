<%*
// Datum aus dem Dateinamen (YY-MM-DD-…), sonst heute
let d = moment(tp.file.title.slice(0, 8), "YY-MM-DD", true);
if (!d.isValid()) d = moment();
// Wochentag immer englisch, unabhängig von der Obsidian-Sprache: monday … sunday
const day = d.clone().locale("en").format("dddd").toLowerCase();
// Pfad einer Daily Note (wie in den Daily-Notes-Einstellungen)
const link = (m) => "01 - Daily/" + m.format("YYYY/MM-MMMM/YY-MM-DD-dddd");
-%>
---
cssclasses:
  - <% day %>
tags:
  - daily
  - daily/<% day %>
version:
---
# <% d.format("dddd, DD.MM.YYYY") %>

### ToDos:

- [ ] <% tp.file.cursor() %>

***
### Ideen:

***
#### Erledigt:

---
### Links:

<< [[<% link(d.clone().subtract(1, "day")) %>|Yesterday]] | [[<% link(d.clone().add(1, "day")) %>|Tomorrow]] >>
%%created: <% tp.date.now("YYYY-MM-DD HH:mm") %>%%
