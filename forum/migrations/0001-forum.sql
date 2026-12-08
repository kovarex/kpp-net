-- kpp.net's forum (forum/README.md): categories of boards, boards of topics, topics of posts written in Markdown, and
-- who read, follows and moderates what. Times are UTC. A board's and a topic's counts and last post are forum.cgi's to
-- keep (ForumData::refresh). Statements end with a semicolon at the end of a line, which the tests split on.

CREATE TABLE forum_category (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  position INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_board (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  category_id INT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  description VARCHAR(500) NOT NULL DEFAULT '',
  position INT NOT NULL DEFAULT 0,
  locked TINYINT(1) NOT NULL DEFAULT 0,
  topic_count INT UNSIGNED NOT NULL DEFAULT 0,
  post_count INT UNSIGNED NOT NULL DEFAULT 0,
  last_post_id INT UNSIGNED NULL,
  KEY category (category_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_topic (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  board_id INT UNSIGNED NOT NULL,
  title VARCHAR(200) NOT NULL,
  author VARCHAR(39) NOT NULL,
  created DATETIME NOT NULL,
  first_post_id INT UNSIGNED NULL,
  last_post_id INT UNSIGNED NULL,
  reply_count INT UNSIGNED NOT NULL DEFAULT 0,
  view_count INT UNSIGNED NOT NULL DEFAULT 0,
  sticky TINYINT(1) NOT NULL DEFAULT 0,
  locked TINYINT(1) NOT NULL DEFAULT 0,
  approved TINYINT(1) NOT NULL DEFAULT 1,
  deleted TINYINT(1) NOT NULL DEFAULT 0,
  KEY board_order (board_id, deleted, sticky, last_post_id),
  FULLTEXT KEY title_words (title)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_post (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  topic_id INT UNSIGNED NOT NULL,
  author VARCHAR(39) NOT NULL,
  created DATETIME NOT NULL,
  edited DATETIME NULL,
  edited_by VARCHAR(39) NULL,
  body MEDIUMTEXT NOT NULL,
  approved TINYINT(1) NOT NULL DEFAULT 1,
  deleted TINYINT(1) NOT NULL DEFAULT 0,
  KEY topic_order (topic_id, id),
  KEY author_order (author, id),
  FULLTEXT KEY body_words (body)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_user (
  name VARCHAR(39) NOT NULL PRIMARY KEY,
  joined DATETIME NOT NULL,
  post_count INT UNSIGNED NOT NULL DEFAULT 0,
  approved_posts INT UNSIGNED NOT NULL DEFAULT 0,
  moderator TINYINT(1) NOT NULL DEFAULT 0,
  banned TINYINT(1) NOT NULL DEFAULT 0,
  read_before INT UNSIGNED NOT NULL DEFAULT 0,
  last_post DATETIME NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_read (
  name VARCHAR(39) NOT NULL,
  topic_id INT UNSIGNED NOT NULL,
  last_post_id INT UNSIGNED NOT NULL,
  PRIMARY KEY (name, topic_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_watch (
  name VARCHAR(39) NOT NULL,
  topic_id INT UNSIGNED NOT NULL,
  notified TINYINT(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (name, topic_id),
  KEY topic (topic_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_report (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  post_id INT UNSIGNED NOT NULL,
  reporter VARCHAR(39) NOT NULL,
  reason VARCHAR(1000) NOT NULL,
  created DATETIME NOT NULL,
  closed_by VARCHAR(39) NULL,
  KEY open_reports (closed_by, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_log (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  time DATETIME NOT NULL,
  moderator VARCHAR(39) NOT NULL,
  action VARCHAR(40) NOT NULL,
  target VARCHAR(300) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE forum_mail (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  time DATETIME NOT NULL,
  name VARCHAR(39) NOT NULL,
  KEY sent (time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO forum_category (id, name, position) VALUES (1, 'kpp', 1), (2, 'Other', 2);

INSERT INTO forum_board (category_id, name, description, position, locked) VALUES
  (1, 'Announcements', 'News about kpp and kpp.net. Moderators start the topics; everyone replies.', 1, 1),
  (1, 'General', 'Anything about kpp.', 2, 0),
  (1, 'Help', 'Questions about writing, building and running kpp programs.', 3, 0),
  (1, 'Libraries', 'The libraries on kpp.net: releases, questions and requests.', 4, 0),
  (1, 'Ideas', 'What kpp could do next.', 5, 0),
  (2, 'Off topic', 'Anything else.', 1, 0);
