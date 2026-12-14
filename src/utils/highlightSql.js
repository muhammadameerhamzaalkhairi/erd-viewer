// Just enough SQL colouring for reading. Joining the tokens gives the input back.

const KEYWORDS = new Set(
  `ADD AFTER ALL ALTER AND ANY APPLY AS ASC BEGIN BETWEEN BREAK BY CALL CASCADE CASE CATCH CHECK CLOSE COALESCE COLUMN
  COMMIT CONSTRAINT CONTINUE CONVERT CAST CREATE CROSS CURSOR DEALLOCATE DECLARE DEFAULT DELETE DELIMITER DESC DISTINCT
  DO DROP EACH ELSE ELSEIF END EXCEPT EXEC EXECUTE EXISTS FETCH FOR FOREIGN FROM FULL FUNCTION GO GROUP HAVING IDENTITY
  IF IN INDEX INNER INSERT INSTEAD INTERSECT INTO IS JOIN KEY LANGUAGE LEFT LIKE LIMIT LOOP MERGE NEXT NOCOUNT NOT NULL
  OF OFF OFFSET ON OPEN OR ORDER OUTER OUTPUT OVER PARTITION PRIMARY PRINT PROC PROCEDURE RAISERROR REFERENCES REPLACE
  RETURN RETURNS RIGHT ROLLBACK ROW ROWS SELECT SET TABLE THEN THROW TO TOP TRAN TRANSACTION TRIGGER TRUNCATE TRY UNION
  UNIQUE UPDATE USING VALUES VIEW WHEN WHERE WHILE WITH`.split(/\s+/),
)

// Order matters: comments and strings come first so nothing inside them is coloured.
const PATTERN =
  /(\/\*[\s\S]*?(?:\*\/|$)|--[^\n]*)|(N?'(?:[^']|'')*(?:'|$))|(\[[^\]\n]*\]|"[^"\n]*"|`[^`\n]*`)|(@@?[\w$#]+)|(\b\d+(?:\.\d+)?\b)|([A-Za-z_#][\w$#]*)/g

const TYPES = ['comment', 'string', null, 'variable', 'number', 'word']

export function highlightSql(sql) {
  const tokens = []
  let last = 0
  const plain = (text) => {
    if (!text) return
    const previous = tokens.at(-1)
    if (previous && !previous.type) previous.text += text
    else tokens.push({ type: null, text })
  }
  for (const match of sql.matchAll(PATTERN)) {
    plain(sql.slice(last, match.index))
    const text = match[0]
    let type = TYPES[match.slice(1).findIndex((group) => group !== undefined)]
    if (type === 'word') type = KEYWORDS.has(text.toUpperCase()) ? 'keyword' : null
    if (type) tokens.push({ type, text })
    else plain(text)
    last = match.index + text.length
  }
  plain(sql.slice(last))
  return tokens
}
