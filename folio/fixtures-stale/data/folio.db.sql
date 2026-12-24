-- Folio's three notes, and a session that has a note open which is not among them: none of it is taken.
BEGIN TRANSACTION;
CREATE TABLE note(id INTEGER PRIMARY KEY,folder TEXT NOT NULL,title TEXT NOT NULL,body TEXT NOT NULL);
INSERT INTO note VALUES(1,'Home','A quieter Sunday','Put the kettle on.'||char(10)||'Leave the phone on the shelf.'||char(10)||'Walk to the bakery before nine.');
INSERT INTO note VALUES(2,'Travel','A morning in Yazd','بادگیرهای یزد'||char(10)||'The shadows of the wind towers stretch all the way across the square.');
INSERT INTO note VALUES(3,'Studio','Notes on color','Ink blue for the shadows, apricot for the edges of buildings at sunset.');
CREATE TABLE session(id INTEGER PRIMARY KEY, snapshot TEXT NOT NULL);
INSERT INTO session VALUES(1,'(moi-navigation 1 library ((library (note 99 #(99 "Home" "Gone" "")) (library #f "Home")) (search (search #f "yazd"))))');
COMMIT;
PRAGMA user_version = 1;
