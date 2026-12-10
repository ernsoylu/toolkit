function t = port_type(type, sec, field)
%PORT_TYPE Data type text for a module port: boolean, a built-in integer type, or a type in the
%   project dictionary SEC ('Design Data' section of <name>.sldd, toolkit.sldd included);
%   a dictionary enum X becomes 'Enum: X'. Anything else is an error naming FIELD.
if any(strcmp(type, {'boolean', 'int8', 'uint8', 'int16', 'uint16', 'int32', 'uint32'}))
    t = type;
    return
end
try
    v = getValue(getEntry(sec, type));
catch
    v = [];
end
if isa(v, 'Simulink.data.dictionary.EnumTypeDefinition')
    t = ['Enum: ' type];
elseif isa(v, 'Simulink.NumericType') || isa(v, 'Simulink.AliasType')
    t = type;
else
    error('toolkit:invalid', ['%s: type "%s" is not boolean, a built-in integer type (int8 .. ' ...
        'uint32) or a type in the project dictionary (toolkit.sldd included).'], field, type);
end
end
