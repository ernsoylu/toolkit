function write_text(file, txt)
%WRITE_TEXT Write text to a file (UTF-8, as is).
fid = fopen(file, 'w', 'n', 'UTF-8');
if fid < 0, error('toolkit:write', 'Cannot write %s.', file); end
c = onCleanup(@() fclose(fid));
fwrite(fid, unicode2native(txt, 'UTF-8'));
end
