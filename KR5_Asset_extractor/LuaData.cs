using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace KR5Extractor {
    // Decode only data tables in an isolated Lua state without standard libraries.
    sealed class LuaData : IDisposable {
        const string RuntimeHash = "C676D733ABA73E110C6A307454342E99055EF47EECE098DE19AABC7E38C0EA4A";
        readonly string dll;
        IntPtr library;
        [DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern IntPtr LoadLibraryEx(string name, IntPtr file, uint flags);
        [DllImport("kernel32", CharSet = CharSet.Ansi, SetLastError = true)]
        static extern IntPtr GetProcAddress(IntPtr module, string name);
        [DllImport("kernel32", SetLastError = true)]
        static extern bool FreeLibrary(IntPtr module);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate IntPtr NewState();
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate void Close(IntPtr l);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Load(IntPtr l, byte[] data, UIntPtr size, string name);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Call(IntPtr l, int args, int results, int error);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int GetInt(IntPtr l, int index);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int GetTop(IntPtr l);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate void SetTop(IntPtr l, int index);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate void PushNil(IntPtr l);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate IntPtr ToStringFn(IntPtr l, int index, out UIntPtr size);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate double ToNumber(IntPtr l, int index);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate IntPtr ToPointer(IntPtr l, int index);
        NewState newState; Close close; Load load; Call call; GetInt type, next, boolean;
        GetTop top; SetTop setTop; PushNil nil; ToStringFn str; ToNumber number; ToPointer pointer;
        public LuaData(string executable) { dll = Path.Combine(Path.GetDirectoryName(Path.GetFullPath(executable)), "lua51.dll"); }
        T Bind<T>(string name) where T : class {
            IntPtr p = GetProcAddress(library, name);
            if (p == IntPtr.Zero) throw new InvalidDataException("Missing LuaJIT function: " + name);
            return Marshal.GetDelegateForFunctionPointer(p, typeof(T)) as T;
        }
        void Init() {
            if (library != IntPtr.Zero) return;
            if (!File.Exists(dll)) throw new FileNotFoundException("KR5 lua51.dll was not found beside the executable.", dll);
            using (SHA256 sha = SHA256.Create())
            using (FileStream input = File.OpenRead(dll)) {
                string hash = BitConverter.ToString(sha.ComputeHash(input)).Replace("-", "");
                if (hash != RuntimeHash) throw new InvalidDataException("This KR5 lua51.dll version is unsupported.");
            }
            library = LoadLibraryEx(dll, IntPtr.Zero, 0x00000100U | 0x00000800U);
            if (library == IntPtr.Zero) throw new InvalidDataException("Could not load the KR5 LuaJIT library.");
            try {
                newState = Bind<NewState>("luaL_newstate"); close = Bind<Close>("lua_close");
                load = Bind<Load>("luaL_loadbuffer"); call = Bind<Call>("lua_pcall");
                type = Bind<GetInt>("lua_type"); top = Bind<GetTop>("lua_gettop");
                setTop = Bind<SetTop>("lua_settop"); nil = Bind<PushNil>("lua_pushnil");
                next = Bind<GetInt>("lua_next"); str = Bind<ToStringFn>("lua_tolstring");
                number = Bind<ToNumber>("lua_tonumber"); boolean = Bind<GetInt>("lua_toboolean");
                pointer = Bind<ToPointer>("lua_topointer");
            } catch { FreeLibrary(library); library = IntPtr.Zero; throw; }
        }
        byte[] ReadString(IntPtr l, int index) {
            UIntPtr n; IntPtr p = str(l, index, out n);
            if (p == IntPtr.Zero || n.ToUInt64() > 67108864UL) throw new InvalidDataException("Invalid Lua string.");
            byte[] result = new byte[(int)n.ToUInt64()]; Marshal.Copy(p, result, 0, result.Length); return result;
        }
        static string Quote(byte[] bytes) {
            StringBuilder s = new StringBuilder("\"");
            foreach (byte b in bytes) {
                if (b == 34 || b == 92) s.Append('\\').Append((char)b);
                else if (b >= 32 && b <= 126) s.Append((char)b);
                else s.Append('\\').Append(b.ToString("D3", CultureInfo.InvariantCulture));
            }
            return s.Append('"').ToString();
        }
        static readonly string[] FieldOrder = { "a_name", "size", "trim", "a_size", "f_quad", "alias", "prefix", "to", "from" };
        static int Priority(string key) { int i = Array.IndexOf(FieldOrder, key); return i < 0 ? 100 : i; }
        string Value(IntPtr l, int index, int depth, HashSet<IntPtr> active, ref int count, string[] prefixes) {
            if (depth > 24 || ++count > 4000000) throw new InvalidDataException("Lua table exceeds the limit.");
            switch (type(l, index)) {
                case 0: return "nil";
                case 1: return boolean(l, index) != 0 ? "true" : "false";
                case 3:
                    double d = number(l, index);
                    if (Double.IsNaN(d) || Double.IsInfinity(d)) throw new InvalidDataException("Invalid Lua number.");
                    return d.ToString("R", CultureInfo.InvariantCulture);
                case 4: return Quote(ReadString(l, index));
                case 5: break;
                default: throw new InvalidDataException("Lua table contains unsupported values.");
            }
            int absolute = index > 0 ? index : top(l) + index + 1;
            IntPtr id = pointer(l, absolute);
            if (!active.Add(id)) throw new InvalidDataException("Cyclic Lua table.");
            List<KeyValuePair<string, string>> fields = new List<KeyValuePair<string, string>>();
            nil(l);
            while (next(l, absolute) != 0) {
                int keyType = type(l, -2); string key, label;
                if (keyType == 4) {
                    byte[] bytes = ReadString(l, -2); label = Encoding.UTF8.GetString(bytes);
                    key = Regex.IsMatch(label, @"^[A-Za-z_][A-Za-z0-9_]*$") ? label : "[" + Quote(bytes) + "]";
                } else if (keyType == 3) {
                    label = number(l, -2).ToString("R", CultureInfo.InvariantCulture); key = "[" + label + "]";
                } else throw new InvalidDataException("Unsupported Lua key.");
                if (depth == 0 && prefixes != null && !prefixes.Any(p => label.StartsWith(p, StringComparison.Ordinal))) {
                    setTop(l, top(l) - 1); continue;
                }
                string value = Value(l, -1, depth + 1, active, ref count, prefixes);
                fields.Add(new KeyValuePair<string, string>(key, value));
                setTop(l, top(l) - 1);
            }
            active.Remove(id);
            if (depth == 0 && prefixes != null && fields.Count == 0) throw new InvalidDataException("Lua filter returned no results.");
            if (fields.Count > 0 && fields.All(f => Regex.IsMatch(f.Key, @"^\[[1-9][0-9]*\]$"))) {
                var array = fields.Select(f => new { Index = Int32.Parse(f.Key.Substring(1, f.Key.Length - 2), CultureInfo.InvariantCulture), f.Value })
                                  .OrderBy(f => f.Index).ToList();
                if (array.Select((f, i) => f.Index == i + 1).All(x => x))
                    return "{" + String.Join(", ", array.Select(f => f.Value)) + "}";
            }
            StringBuilder result = new StringBuilder("{");
            foreach (var field in fields.OrderBy(f => Priority(f.Key)).ThenBy(f => f.Key, StringComparer.Ordinal))
                result.Append(field.Key).Append(" = ").Append(field.Value).Append(",\n");
            return result.Append('}').ToString();
        }
        public byte[] Decode(byte[] data) { return Decode(data, null); }
        public byte[] Decode(byte[] data, string[] prefixes) {
            if (prefixes == null && (data.Length < 3 || data[0] != 0x1b || data[1] != (byte)'L' || data[2] != (byte)'J')) return data;
            Init(); IntPtr l = newState();
            if (l == IntPtr.Zero) throw new InvalidOperationException("Could not create a LuaJIT state.");
            try {
                if (load(l, data, new UIntPtr((uint)data.Length), "KR5 data") != 0 || call(l, 0, 1, 0) != 0) {
                    string message = type(l, -1) == 4 ? Encoding.UTF8.GetString(ReadString(l, -1)) : "erro Lua";
                    throw new InvalidDataException("Could not read LuaJIT data: " + message);
                }
                if (type(l, -1) != 5) throw new InvalidDataException("The LuaJIT file does not return a table.");
                int count = 0;
                return Encoding.UTF8.GetBytes("return " + Value(l, -1, 0, new HashSet<IntPtr>(), ref count, prefixes) + "\n");
            } finally { close(l); }
        }
        public void Dispose() { if (library != IntPtr.Zero) { FreeLibrary(library); library = IntPtr.Zero; } }
    }
}
