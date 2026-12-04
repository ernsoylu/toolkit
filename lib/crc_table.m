function T = crc_table(poly, w)
%CRC_TABLE 256-entry table of a non-reflected CRC (MSB first) of width w (8 or 16) for the
% Crc8 / Crc16 blocks in lib_can: T(b+1) = CRC register after shifting byte b through
% the polynomial, i.e. crc = T(top byte XOR data byte + 1) XOR (crc << 8).
c = (0:255)' * 2^(w-8); top = 2^(w-1);
for k = 1:8
    hi = c >= top;
    c = mod(c*2, 2^w);
    c(hi) = bitxor(c(hi), poly);
end
T = cast(c', sprintf('uint%d', w));
end
