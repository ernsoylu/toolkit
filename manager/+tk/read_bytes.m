function b = read_bytes(f)
%READ_BYTES Contents of file F as a uint8 column.
fid = fopen(f, 'r');
if fid < 0, error('toolkit:io', 'Cannot read %s.', f); end
b = fread(fid, Inf, '*uint8');
fclose(fid);
end
