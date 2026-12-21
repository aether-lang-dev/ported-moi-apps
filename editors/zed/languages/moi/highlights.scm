["(" ")" "[" "]" "{" "}"] @punctuation.bracket
[(comment) (block_comment) (directive)] @comment
(number) @number
(character) @constant
(boolean) @boolean
(string) @string
(escape_sequence) @string.escape
(symbol) @variable

; Scheme parses all three delimiters as lists. Only parentheses start a call.
; In particular, [count event] and [name value] contain ordinary identifiers.
(list "(" . (symbol) @function
  (#not-match? @function "^(def|defsignal|defcomputed|defn|defview|defmemo|defevent|defstruct|fn)$"))
((symbol) @constant (#match? @constant "^:"))
((symbol) @property (#match? @property "^[^ ]+\\.[^ ]+$"))
(list "(" . (symbol) @keyword
  (#match? @keyword "^(library|import|open|export|rename|prefix|only|except|if|let\\*?|cond|when|match|case|unless|bind|fields|if-let|when-let|test|test-each|expect|expect-near|expect-raises|with-fixture|fn|->>?|as->|def|defsignal|defcomputed|defn|defstruct|defview|defmemo|defevent|define|lambda|define-syntax)$"))
(list "(" . (symbol) @_declaration . [(comment) (block_comment)]* . (symbol) @function
  (#match? @_declaration "^(defn|defview|defmemo|defevent)$"))
(list "(" . (symbol) @_declaration . [(comment) (block_comment)]* . (symbol) @type
  (#match? @_declaration "^(defstruct)$"))
((symbol) @property (#match? @property "^\\.[^0-9.][^ .]*$"))

; Markers only have a special meaning directly under a branch owner.
(list "(" . (symbol) @_owner
  (list "(" . (symbol) @keyword)
  (#match? @_owner "^(defevent|match|cond)$")
  (#match? @keyword "^(on|else|when)$"))
(list "(" . (symbol) @_owner
  (list "(" . (symbol) @_on . (symbol) . (list "[") . [(comment) (block_comment)]* . (symbol) @keyword)
  (#match? @_owner "^(defevent|match)$")
  (#eq? @_on "on")
  (#eq? @keyword "when"))
(list "(" . (symbol) @_owner
  (list "(" . (_) . [(comment) (block_comment)]* . (symbol) @keyword)
  (#eq? @_owner "match")
  (#eq? @keyword "when"))
(list "(" . (symbol) @_owner
  (list "(" (symbol) @operator)
  (#match? @_owner "^(cond|match|defevent)$")
  (#eq? @operator "=>"))

(list "(" . (symbol) @_assertion
  (symbol) @operator
  (#match? @_assertion "^(expect|expect-near)$")
  (#eq? @operator "=>"))
