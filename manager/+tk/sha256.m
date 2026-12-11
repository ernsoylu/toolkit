function h = sha256(x)
%SHA256 Lower-case hex SHA-256 of text (UTF-8) or bytes (uint8).
if ischar(x) || isstring(x), x = unicode2native(char(x), 'UTF-8'); end
md = java.security.MessageDigest.getInstance('SHA-256');
h = lower(reshape(dec2hex(typecast(md.digest(x(:)), 'uint8'))', 1, []));
end
