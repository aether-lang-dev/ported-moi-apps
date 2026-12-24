-- A notebook as Folio left it: eight notes more than it starts with, one of
-- them open with changes that were not saved. Made by moi's own Folio, but
-- for note 9, whose lines end as Windows ends them, and note 10, which has
-- nothing in it but its title.
BEGIN TRANSACTION;
CREATE TABLE note(id INTEGER PRIMARY KEY,folder TEXT NOT NULL,title TEXT NOT NULL,body TEXT NOT NULL);
INSERT INTO note VALUES(1,'Home','A quieter Sunday','Put the kettle on.'||char(10)||'Leave the phone on the shelf.'||char(10)||'Walk to the bakery before nine.');
INSERT INTO note VALUES(2,'Travel','A morning in Yazd','بادگیرهای یزد'||char(10)||'The shadows of the wind towers stretch all the way across the square.');
INSERT INTO note VALUES(3,'Studio','Notes on color','Ink blue for the shadows, apricot for the edges of buildings at sunset.');
INSERT INTO note VALUES(4,'Studio','A title that runs on well past the eighty characters a card shows, and family 👩‍👩‍👧 right where it is cut','First line'||char(10)||'second line ☕️');
INSERT INTO note VALUES(5,'Home','Café crème','Crème brûlée, ÉCLAIR and a Straße');
INSERT INTO note VALUES(6,'Travel','یادداشت فارسی','این یک یادداشت است');
INSERT INTO note VALUES(7,'Studio','Seven','');
INSERT INTO note VALUES(8,'Studio','Eight','x');
INSERT INTO note VALUES(9,'Home','Nine','one'||char(13)||char(10)||'two');
INSERT INTO note VALUES(10,'Travel','Ten','');
CREATE TABLE session(id INTEGER PRIMARY KEY, snapshot TEXT NOT NULL);
INSERT INTO session VALUES(1,'(moi-navigation 1 library ((library (note 5 #(5 "Home" "Café crème (draft)" "Crème brûlée, ÉCLAIR and a Straße and more")) (library #f "All")) (search (search #f ""))))');
COMMIT;
PRAGMA user_version = 1;
