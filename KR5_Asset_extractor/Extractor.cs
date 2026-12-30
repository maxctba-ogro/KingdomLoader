using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.ComponentModel;
using System.Windows.Forms;

namespace KR5Extractor {
    static class Paths {
        public const string Prefix = "mods/KR5Towers/";
        public static string Relative(string value) {
            if (String.IsNullOrWhiteSpace(value) || value.IndexOf('\\') >= 0 || value.IndexOf(':') >= 0 ||
                value.StartsWith("/") || value.Split('/').Any(p => p.Length == 0 || p == "." || p == ".." || p.StartsWith(".")))
                throw new InvalidDataException("Invalid path: " + value);
            return value;
        }
        public static string Destination(string value) {
            value = Relative(value);
            if (!value.StartsWith(Prefix, StringComparison.Ordinal)) throw new InvalidDataException("Destination outside " + Prefix + ": " + value);
            return value;
        }
        public static string Under(string root, string relative) {
            Relative(relative);
            string full = Path.GetFullPath(Path.Combine(root, relative.Replace('/', Path.DirectorySeparatorChar)));
            string prefix = Path.GetFullPath(root).TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;
            if (!full.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException("Destination is outside the allowed folder.");
            return full;
        }
        public static void NoLinks(string root, string full) {
            string current = Path.GetFullPath(root);
            string end = Path.GetFullPath(full);
            if (!(end.Equals(current, StringComparison.OrdinalIgnoreCase) ||
                  end.StartsWith(current.TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)))
                throw new InvalidDataException("Destination is outside the loader folder.");
            while (true) {
                if ((File.Exists(current) || Directory.Exists(current)) &&
                    (File.GetAttributes(current) & FileAttributes.ReparsePoint) != 0)
                    throw new IOException("Links and junctions are not allowed: " + current);
                if (current.Equals(end, StringComparison.OrdinalIgnoreCase)) break;
                string rest = end.Substring(current.Length).TrimStart(Path.DirectorySeparatorChar);
                int split = rest.IndexOf(Path.DirectorySeparatorChar);
                current = Path.Combine(current, split < 0 ? rest : rest.Substring(0, split));
            }
        }
    }

    sealed class Archive : IDisposable {
        sealed class Entry { public uint Crc, Packed, Size, Offset; public ushort Method, Flags; }
        readonly FileStream stream;
        readonly BinaryReader reader;
        readonly Dictionary<string, Entry> entries = new Dictionary<string, Entry>(StringComparer.Ordinal);
        long start, central;
        static readonly uint[] CrcTable = MakeTable();
        static uint[] MakeTable() {
            uint[] table = new uint[256];
            for (uint i = 0; i < 256; i++) {
                uint n = i;
                for (int j = 0; j < 8; j++) n = (n & 1) != 0 ? 0xedb88320U ^ (n >> 1) : n >> 1;
                table[i] = n;
            }
            return table;
        }
        static uint Crc(byte[] bytes) {
            uint crc = 0xffffffffU;
            foreach (byte b in bytes) crc = CrcTable[(crc ^ b) & 255] ^ (crc >> 8);
            return ~crc;
        }
        public Archive(string path) {
            stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
            reader = new BinaryReader(stream);
            try { Open(); } catch { reader.Dispose(); throw; }
        }
        void Open() {
            if (stream.Length < 22) throw new InvalidDataException("File is too small to contain a ZIP archive.");
            int count = (int)Math.Min(stream.Length, 65557);
            stream.Position = stream.Length - count;
            byte[] tail = reader.ReadBytes(count);
            int e = -1;
            for (int i = count - 22; i >= 0; i--) {
                if (BitConverter.ToUInt32(tail, i) == 0x06054b50U &&
                    i + 22 + BitConverter.ToUInt16(tail, i + 20) == count) { e = i; break; }
            }
            if (e < 0) throw new InvalidDataException("No ZIP archive found.");
            ushort disk = BitConverter.ToUInt16(tail, e + 4), disk2 = BitConverter.ToUInt16(tail, e + 6);
            ushort onDisk = BitConverter.ToUInt16(tail, e + 8), total = BitConverter.ToUInt16(tail, e + 10);
            uint size = BitConverter.ToUInt32(tail, e + 12), offset = BitConverter.ToUInt32(tail, e + 16);
            if (disk != 0 || disk2 != 0 || onDisk != total || total == 65535 || size == UInt32.MaxValue || offset == UInt32.MaxValue)
                throw new InvalidDataException("Split ZIP and ZIP64 are unsupported.");
            long end = stream.Length - count + e;
            central = end - size;
            start = central - offset;
            if (start < 0 || central < start || total == 0) throw new InvalidDataException("Invalid ZIP directory.");
            stream.Position = start;
            if (reader.ReadUInt32() != 0x04034b50U) throw new InvalidDataException("Invalid ZIP start.");
            stream.Position = central;
            for (int i = 0; i < total; i++) {
                if (reader.ReadUInt32() != 0x02014b50U) throw new InvalidDataException("Invalid central directory entry.");
                reader.ReadUInt16(); reader.ReadUInt16();
                ushort flags = reader.ReadUInt16(), method = reader.ReadUInt16();
                reader.ReadUInt32();
                uint crc = reader.ReadUInt32(), packed = reader.ReadUInt32(), unpacked = reader.ReadUInt32();
                ushort nameLen = reader.ReadUInt16(), extra = reader.ReadUInt16(), comment = reader.ReadUInt16();
                reader.ReadUInt16(); reader.ReadUInt16(); reader.ReadUInt32();
                uint local = reader.ReadUInt32();
                byte[] nameBytes = reader.ReadBytes(nameLen);
                string name = ((flags & 0x800) != 0 ? Encoding.UTF8 : Encoding.GetEncoding(437)).GetString(nameBytes);
                stream.Seek((long)extra + comment, SeekOrigin.Current);
                if (name.EndsWith("/")) continue;
                if (entries.ContainsKey(name)) throw new InvalidDataException("Duplicate entry: " + name);
                entries.Add(name, new Entry { Crc = crc, Packed = packed, Size = unpacked, Offset = local, Method = method, Flags = flags });
            }
            if (stream.Position != end) throw new InvalidDataException("Inconsistent ZIP directory size.");
        }
        public bool Has(string name) { return entries.ContainsKey(name); }
        public byte[] Read(string name) {
            Entry e;
            if (!entries.TryGetValue(name, out e)) throw new FileNotFoundException("Resource missing from archive: " + name);
            if ((e.Flags & 1) != 0 || (e.Method != 0 && e.Method != 8) || e.Size > 268435456 || e.Packed > 268435456)
                throw new InvalidDataException("Unsupported entry: " + name);
            long local = start + e.Offset;
            if (local < start || local >= central) throw new InvalidDataException("Invalid offset: " + name);
            stream.Position = local;
            if (reader.ReadUInt32() != 0x04034b50U) throw new InvalidDataException("Invalid local header: " + name);
            reader.ReadUInt16(); reader.ReadUInt16(); reader.ReadUInt16(); reader.ReadUInt32();
            reader.ReadUInt32(); reader.ReadUInt32(); reader.ReadUInt32();
            ushort nameLen = reader.ReadUInt16(), extra = reader.ReadUInt16();
            byte[] localName = reader.ReadBytes(nameLen);
            string decoded = ((e.Flags & 0x800) != 0 ? Encoding.UTF8 : Encoding.GetEncoding(437)).GetString(localName);
            if (decoded != name) throw new InvalidDataException("Inconsistent local name: " + name);
            stream.Seek(extra, SeekOrigin.Current);
            if (stream.Position + e.Packed > central) throw new InvalidDataException("Truncated entry: " + name);
            byte[] packed = reader.ReadBytes((int)e.Packed);
            byte[] result;
            if (e.Method == 0) result = packed;
            else {
                using (MemoryStream input = new MemoryStream(packed))
                using (DeflateStream deflate = new DeflateStream(input, CompressionMode.Decompress))
                using (MemoryStream output = new MemoryStream()) {
                    byte[] buffer = new byte[81920];
                    int n;
                    while ((n = deflate.Read(buffer, 0, buffer.Length)) > 0) {
                        if (output.Length + n > e.Size) throw new InvalidDataException("Size limit exceeded: " + name);
                        output.Write(buffer, 0, n);
                    }
                    result = output.ToArray();
                }
            }
            if (result.Length != e.Size || Crc(result) != e.Crc) throw new InvalidDataException("Invalid CRC or size: " + name);
            return result;
        }
        public void Dispose() { reader.Dispose(); }
    }

    sealed class Item {
        public string Kind, Tower, Source, SourceKey, Dest, DestKey, Recipe;
        public bool Required;
        static string[] SplitKey(string s) {
            int i = s.IndexOf('#');
            return i < 0 ? new string[] { s, "" } : new string[] { s.Substring(0, i), s.Substring(i + 1) };
        }
        public static List<Item> Load(string path) {
            List<Item> items = new List<Item>();
            foreach (string line in File.ReadAllLines(path, Encoding.UTF8)) {
                string[] c = line.Split('|').Select(x => x.Trim()).ToArray();
                if (c.Length != 8 || (c[1] != "copy" && c[1] != "lua" && c[1] != "animation" && c[1] != "frame")) continue;
                string[] src = SplitKey(c[3]), dst = SplitKey(c[4]);
                Paths.Relative(src[0]); Paths.Destination(dst[0]);
                if (c[5] != "yes" && c[5] != "no") throw new InvalidDataException("Invalid required flag: " + line);
                if (c[1] == "frame" && (src[1].Length == 0 || dst[1].Length == 0))
                    throw new InvalidDataException("Missing frame name: " + line);
                items.Add(new Item { Kind = c[1], Tower = c[2], Source = src[0], SourceKey = src[1],
                    Dest = dst[0], DestKey = dst[1], Required = c[5] == "yes", Recipe = c[6] });
            }
            if (items.Count == 0) throw new InvalidDataException("Empty catalog.");
            return items;
        }
    }

    sealed class Page {
        public int Width, Height, Unit, Bytes, Stride;
        public byte[] Data, Header;
        public static Page Decode(byte[] bytes, bool hd) {
            Page p = new Page();
            if (hd) {
                if (bytes.Length < 128 || Encoding.ASCII.GetString(bytes, 0, 4) != "DDS " ||
                    Encoding.ASCII.GetString(bytes, 84, 4) != "DXT5") throw new InvalidDataException("Expected DXT5 DDS.");
                p.Width = BitConverter.ToInt32(bytes, 16); p.Height = BitConverter.ToInt32(bytes, 12);
                p.Unit = 4; p.Bytes = 16; p.Stride = p.Width / 4;
                if (p.Width <= 0 || p.Height <= 0 || p.Width % 4 != 0 || p.Height % 4 != 0 ||
                    (long)p.Stride * (p.Height / 4) * 16 > bytes.Length - 128)
                    throw new InvalidDataException("Invalid DDS dimensions.");
                p.Header = bytes.Take(128).ToArray();
                int length = checked(p.Stride * (p.Height / 4) * 16);
                p.Data = new byte[length]; Buffer.BlockCopy(bytes, 128, p.Data, 0, length);
            } else {
                using (MemoryStream input = new MemoryStream(bytes))
                using (Image image = Image.FromStream(input))
                using (Bitmap bitmap = new Bitmap(image.Width, image.Height, PixelFormat.Format32bppArgb)) {
                    p.Width = image.Width; p.Height = image.Height; p.Unit = 1; p.Bytes = 4; p.Stride = p.Width;
                    if ((long)p.Width * p.Height > 67108864L) throw new InvalidDataException("PNG exceeds the size limit.");
                    using (Graphics g = Graphics.FromImage(bitmap)) g.DrawImageUnscaled(image, 0, 0);
                    p.Data = BitmapBytes(bitmap, false, null);
                }
            }
            return p;
        }
        public static byte[] BitmapBytes(Bitmap bitmap, bool write, byte[] data) {
            Rectangle rect = new Rectangle(0, 0, bitmap.Width, bitmap.Height);
            BitmapData locked = bitmap.LockBits(rect, write ? ImageLockMode.WriteOnly : ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            try {
                int stride = checked(bitmap.Width * 4);
                byte[] result = data ?? new byte[checked(stride * bitmap.Height)];
                for (int y = 0; y < bitmap.Height; y++) {
                    IntPtr ptr = IntPtr.Add(locked.Scan0, y * locked.Stride);
                    if (write) Marshal.Copy(result, y * stride, ptr, stride);
                    else Marshal.Copy(ptr, result, y * stride, stride);
                }
                return result;
            } finally { bitmap.UnlockBits(locked); }
        }
        public static byte[] Encode(int width, int height, bool hd, byte[] data, byte[] header) {
            if (hd) {
                byte[] head = (byte[])header.Clone();
                Buffer.BlockCopy(BitConverter.GetBytes(width), 0, head, 16, 4);
                Buffer.BlockCopy(BitConverter.GetBytes(height), 0, head, 12, 4);
                Buffer.BlockCopy(BitConverter.GetBytes(data.Length), 0, head, 20, 4);
                return head.Concat(data).ToArray();
            }
            using (Bitmap bitmap = new Bitmap(width, height, PixelFormat.Format32bppArgb))
            using (MemoryStream output = new MemoryStream()) {
                BitmapBytes(bitmap, true, data);
                bitmap.Save(output, ImageFormat.Png);
                return output.ToArray();
            }
        }
    }

    sealed class Frame {
        public string Name;
        public Page Page;
        public int X, Y, W, H, L, T, Cols, Rows, OutX, OutY, Dx, Dy;
        public int[] Size, Trim;
    }

    sealed class Engine {
        readonly Archive archive;
        readonly LuaData lua;
        readonly List<Item> items;
        readonly Action<string> log;
        readonly HashSet<string> outputs = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        string stage;
        public int OptionalSkipped { get; private set; }
        const string LuaPattern = @"\s*=\s*\{\s*a_name\s*=\s*""([^""]+)""\s*,\s*size\s*=\s*\{([^}]+)\}\s*,\s*trim\s*=\s*\{([^}]+)\}\s*,\s*a_size\s*=\s*\{([^}]+)\}\s*,\s*f_quad\s*=\s*\{([^}]+)\}";
        public Engine(Archive a, List<Item> i, Action<string> l, LuaData d) { archive = a; items = i; log = l; lua = d; }
        static int[] Numbers(string s, int count) {
            int[] n = s.Split(',').Select(x => Int32.Parse(x.Trim(), System.Globalization.CultureInfo.InvariantCulture)).ToArray();
            if (n.Length != count) throw new InvalidDataException("Invalid coordinates: " + s);
            return n;
        }
        public static string FileKey(string relative) {
            using (SHA256 sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(relative))).Replace("-", "").ToLowerInvariant();
        }
        public static string StageFile(string stage, string relative) {
            return Paths.Under(stage, FileKey(relative) + ".tmp");
        }
        void Emit(string dest, byte[] data) {
            Paths.Destination(dest);
            if (!outputs.Add(dest)) throw new InvalidDataException("Duplicate destination: " + dest);
            if (stage == null) return;
            string target = StageFile(stage, dest);
            Directory.CreateDirectory(Path.GetDirectoryName(target));
            File.WriteAllBytes(target, data);
        }
        public List<string> Build(string staging) {
            stage = staging;
            foreach (Item item in items.Where(i => i.Kind != "frame")) {
                if (!archive.Has(item.Source) && !item.Required) {
                    OptionalSkipped++;
                    log("Optional resource skipped; extraction continues: " + item.Source);
                    continue;
                }
                byte[] data = archive.Read(item.Source);
                string[] prefixes = item.Recipe.StartsWith("prefix=", StringComparison.Ordinal)
                    ? item.Recipe.Substring(7).Split(',') : null;
                if (prefixes != null && (item.Kind != "lua" && item.Kind != "animation" || prefixes.Any(p => !Regex.IsMatch(p, @"^\w+$"))))
                    throw new InvalidDataException("Invalid catalog filter: " + item.Recipe);
                if (item.Kind == "lua" || item.Kind == "animation") data = this.lua.Decode(data, prefixes);
                if (item.Kind == "animation" && item.Recipe == "sand-decal") {
                    string text = Encoding.UTF8.GetString(data);
                    Regex patch = new Regex(@"(\btower_sand_lvl4_skill_2_decal_out\s*=\s*\{[^}]*\bto\s*=\s*)47\b");
                    if (patch.Matches(text).Count != 1) throw new InvalidDataException("Sand animation is incompatible with the patch.");
                    data = Encoding.UTF8.GetBytes(patch.Replace(text, "${1}46", 1));
                } else if (item.Kind == "animation" && item.Recipe != "-" && prefixes == null)
                    throw new InvalidDataException("Unknown recipe: " + item.Recipe);
                Emit(item.Dest, data);
            }
            foreach (var group in items.Where(i => i.Kind == "frame").GroupBy(i => i.Dest))
                Pack(group.Key, group.ToList());
            return outputs.OrderBy(x => x, StringComparer.Ordinal).ToList();
        }
        void Pack(string dest, List<Item> rows) {
            bool hd = dest.Contains("/images/hd/");
            if (!hd && !dest.Contains("/images/sd/")) throw new InvalidDataException("Unknown interface resolution: " + dest);
            int unit = hd ? 4 : 1, bytes = hd ? 16 : 4, width = hd ? 1280 : 640;
            Dictionary<string, string> indexes = new Dictionary<string, string>();
            Dictionary<string, Page> pages = new Dictionary<string, Page>();
            List<Frame> frames = new List<Frame>();
            foreach (Item row in rows) {
                string text;
                if (!indexes.TryGetValue(row.Source, out text)) {
                    text = Encoding.UTF8.GetString(this.lua.Decode(archive.Read(row.Source))); indexes.Add(row.Source, text);
                }
                if (!Regex.IsMatch(row.SourceKey, @"^\w+$") || !Regex.IsMatch(row.DestKey, @"^\w+$"))
                    throw new InvalidDataException("Invalid frame name.");
                Match m = Regex.Match(text, @"(?<!\w)" + Regex.Escape(row.SourceKey) + LuaPattern);
                if (!m.Success) throw new InvalidDataException("Missing frame: " + row.Source + "#" + row.SourceKey);
                string pageName = Paths.Relative(m.Groups[1].Value);
                string pagePath = row.Source.Substring(0, row.Source.LastIndexOf('/') + 1) + pageName;
                Page page;
                if (!pages.TryGetValue(pagePath, out page)) {
                    page = Page.Decode(archive.Read(pagePath), hd); pages.Add(pagePath, page);
                }
                int[] size = Numbers(m.Groups[2].Value, 2), trim = Numbers(m.Groups[3].Value, 4);
                int[] dim = Numbers(m.Groups[4].Value, 2), q = Numbers(m.Groups[5].Value, 4);
                if (dim[0] != page.Width || dim[1] != page.Height) throw new InvalidDataException("Inconsistent index dimensions: " + pagePath);
                Frame f = new Frame { Name = row.DestKey, Page = page, X = q[0], Y = q[1], W = q[2], H = q[3], Size = size, Trim = trim };
                f.L = (int)Math.Floor((f.X - 1) / (double)unit); f.T = (int)Math.Floor((f.Y - 1) / (double)unit);
                f.Cols = (int)Math.Ceiling((f.X + f.W + 1) / (double)unit) - f.L;
                f.Rows = (int)Math.Ceiling((f.Y + f.H + 1) / (double)unit) - f.T;
                f.Dx = f.X - f.L * unit; f.Dy = f.Y - f.T * unit;
                if (f.L < 0 || f.T < 0 || f.Cols <= 0 || f.Rows <= 0 ||
                    f.L + f.Cols > page.Stride || (f.T + f.Rows) * unit > page.Height)
                    throw new InvalidDataException("Frame is outside the atlas: " + row.SourceKey);
                frames.Add(f);
            }
            if (frames.Select(f => f.Name).Distinct(StringComparer.Ordinal).Count() != frames.Count)
                throw new InvalidDataException("Duplicate frame name: " + dest);
            frames = frames.OrderByDescending(f => f.Rows).ToList();
            int x = 0, y = 0, rowHeight = 0;
            foreach (Frame f in frames) {
                if (f.Cols > width / unit) throw new InvalidDataException("Frame exceeds atlas width.");
                if (x + f.Cols > width / unit) { y += rowHeight; x = 0; rowHeight = 0; }
                f.OutX = x; f.OutY = y; x += f.Cols; rowHeight = Math.Max(rowHeight, f.Rows);
            }
            int height = checked((y + rowHeight) * unit);
            byte[] packed = new byte[checked((width / unit) * (height / unit) * bytes)];
            string baseName = Path.GetFileNameWithoutExtension(dest);
            string imageName = baseName + "-1." + (hd ? "dds" : "png");
            StringBuilder lua = new StringBuilder("return {\n");
            foreach (Frame f in frames) {
                for (int r = 0; r < f.Rows; r++) {
                    int src = checked(((f.T + r) * f.Page.Stride + f.L) * bytes);
                    int dst = checked(((f.OutY + r) * (width / unit) + f.OutX) * bytes);
                    Buffer.BlockCopy(f.Page.Data, src, packed, dst, f.Cols * bytes);
                }
                lua.Append("  ").Append(f.Name).Append(" = {a_name = \"").Append(imageName)
                    .Append("\", size = {").Append(String.Join(", ", f.Size)).Append("}, trim = {")
                    .Append(String.Join(", ", f.Trim)).Append("}, a_size = {").Append(width).Append(", ").Append(height)
                    .Append("}, f_quad = {").Append(f.OutX * unit + f.Dx).Append(", ").Append(f.OutY * unit + f.Dy)
                    .Append(", ").Append(f.W).Append(", ").Append(f.H).Append("}, alias = {}},\n");
            }
            lua.Append("}\n");
            Emit(dest, Encoding.UTF8.GetBytes(lua.ToString()));
            string imageDest = dest.Substring(0, dest.LastIndexOf('/') + 1) + imageName;
            Emit(imageDest, Page.Encode(width, height, hd, packed, hd ? frames[0].Page.Header : null));
        }
    }

    static class Install {
        static bool Equal(string a, string b) {
            if (new FileInfo(a).Length != new FileInfo(b).Length) return false;
            using (SHA256 sha = SHA256.Create())
            using (FileStream x = File.OpenRead(a))
            using (FileStream y = File.OpenRead(b))
                return sha.ComputeHash(x).SequenceEqual(sha.ComputeHash(y));
        }
        public static bool Run(string exe, string root, string catalog, bool check, Func<string, bool> confirm, Action<string> log) {
            if (!File.Exists(exe)) throw new FileNotFoundException("Select the KR5 source executable.", exe);
            root = Path.GetFullPath(root);
            if (!check) Directory.CreateDirectory(root);
            List<Item> items = Item.Load(catalog);
            using (Archive archive = new Archive(exe))
            using (LuaData lua = new LuaData(exe)) {
                Engine engine = new Engine(archive, items, log, lua);
                if (check) {
                    List<string> checkedFiles = engine.Build(null);
                    log("Source valid. Outputs verified: " + checkedFiles.Count + ". Optional resources skipped: " + engine.OptionalSkipped + "."); return true;
                }
                string targetRoot = Paths.Under(root, "mods/KR5Towers");
                Paths.NoLinks(root, targetRoot);
                Directory.CreateDirectory(targetRoot);
                string id = DateTime.Now.ToString("yyyyMMdd-HHmmss") + "-" + Guid.NewGuid().ToString("N");
                string stage = Path.Combine(targetRoot, ".extract-" + id);
                string backup = Path.Combine(targetRoot, ".backup", id);
                Paths.NoLinks(root, stage); Paths.NoLinks(root, backup);
                Directory.CreateDirectory(stage);
                bool complete = true;
                try {
                    List<string> files = engine.Build(stage);
                    log("Resources prepared: " + files.Count);
                    foreach (string rel in files) {
                        string dest = Paths.Under(root, rel);
                        string prepared = Engine.StageFile(stage, rel);
                        Paths.NoLinks(root, dest);
                        Directory.CreateDirectory(Path.GetDirectoryName(dest));
                        if (File.Exists(dest)) {
                            if (Equal(prepared, dest)) { log("Unchanged: " + rel); continue; }
                            if (!confirm(rel)) { log("Preserved: " + rel); complete = false; continue; }
                            string relative = rel.Substring(Paths.Prefix.Length);
                            string candidate = Path.Combine(backup, relative.Replace('/', Path.DirectorySeparatorChar));
                            string saved = candidate.Length < 240 ? Paths.Under(backup, relative)
                                : Paths.Under(backup, Engine.FileKey(rel) + ".bak");
                            Paths.NoLinks(root, saved);
                            Directory.CreateDirectory(Path.GetDirectoryName(saved));
                            File.Replace(prepared, dest, saved);
                            File.AppendAllText(Path.Combine(backup, "manifest.txt"), rel + "\t" + saved + Environment.NewLine);
                            log("Replaced with backup: " + rel + " -> " + saved);
                        } else {
                            File.Move(prepared, dest); log("Installed: " + rel);
                        }
                    }
                    log((complete ? "Extraction complete." : "Extraction partial. Some existing files were preserved.")
                        + " Optional resources skipped: " + engine.OptionalSkipped + ".");
                    return complete;
                } finally {
                    Paths.NoLinks(root, stage);
                    if (Directory.Exists(stage)) Directory.Delete(stage, true);
                }
            }
        }
    }

    sealed class Window : Form {
        readonly TextBox source = new TextBox(), destination = new TextBox(), output = new TextBox();
        readonly Button browseSource = new Button(), browseDestination = new Button(), check = new Button(), extract = new Button();
        readonly BackgroundWorker worker = new BackgroundWorker();
        readonly string catalog;
        string jobRoot, jobSource;

        public Window(string root, string catalogPath) {
            catalog = catalogPath;
            Text = "KR5 Asset Extractor"; Width = 840; Height = 455;
            StartPosition = FormStartPosition.CenterScreen; MinimumSize = new Size(730, 390);
            AddLabel("KR5 source — Kingdom Rush Alliance.exe", 14, 12);
            source.SetBounds(14, 35, 650, 25);
            browseSource.Text = "Browse"; browseSource.SetBounds(678, 33, 125, 29);
            AddLabel("Destination folder", 14, 72);
            destination.SetBounds(14, 95, 650, 25); destination.ReadOnly = true; destination.Text = root;
            browseDestination.Text = "Change folder"; browseDestination.SetBounds(678, 93, 125, 29);
            check.Text = "Verify"; check.SetBounds(14, 134, 105, 30);
            extract.Text = "Extract resources"; extract.SetBounds(128, 134, 155, 30);
            output.SetBounds(14, 176, 789, 225); output.Multiline = true; output.ReadOnly = true;
            output.ScrollBars = ScrollBars.Vertical;
            output.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            Controls.AddRange(new Control[] { source, destination, browseSource, browseDestination, check, extract, output });
            browseSource.Click += delegate {
                using (OpenFileDialog dialog = new OpenFileDialog()) {
                    dialog.Title = "Select Kingdom Rush Alliance.exe (KR5 source)";
                    dialog.Filter = "Executables (*.exe)|*.exe|All files (*.*)|*.*";
                    dialog.FilterIndex = 1;
                    if (File.Exists(source.Text)) dialog.InitialDirectory = Path.GetDirectoryName(Path.GetFullPath(source.Text));
                    if (dialog.ShowDialog(this) == DialogResult.OK) source.Text = dialog.FileName;
                }
            };
            browseDestination.Click += delegate {
                using (FolderBrowserDialog dialog = new FolderBrowserDialog()) {
                    dialog.Description = "Select the destination folder for mods/KR5Towers.";
                    if (Directory.Exists(destination.Text)) dialog.SelectedPath = destination.Text;
                    if (dialog.ShowDialog(this) == DialogResult.OK) destination.Text = dialog.SelectedPath;
                }
            };
            check.Click += delegate { Start(true); };
            extract.Click += delegate { Start(false); };
            worker.DoWork += delegate(object sender, DoWorkEventArgs e) {
                e.Result = Install.Run(jobSource, jobRoot, catalog, (bool)e.Argument,
                    delegate(string path) {
                        return (bool)Invoke(new Func<bool>(delegate {
                            return MessageBox.Show(this, "Replace " + path + "? A backup will be created.",
                                "Confirm replacement", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;
                        }));
                    }, delegate(string message) {
                        BeginInvoke(new Action(delegate { output.AppendText(message + Environment.NewLine); }));
                    });
            };
            worker.RunWorkerCompleted += delegate(object sender, RunWorkerCompletedEventArgs e) {
                SetControlsEnabled(true);
                if (e.Error != null) {
                    output.AppendText("Error: " + e.Error.Message + Environment.NewLine);
                    MessageBox.Show(this, e.Error.Message, "Extraction failed", MessageBoxButtons.OK, MessageBoxIcon.Error);
                } else if ((bool)e.Result) {
                    MessageBox.Show(this, "Operation completed successfully.", "KR5 Asset Extractor",
                        MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
            };
            FormClosing += delegate(object sender, FormClosingEventArgs e) { if (worker.IsBusy) e.Cancel = true; };
            output.AppendText("Select the KR5 executable and confirm the destination folder." + Environment.NewLine);
        }
        void AddLabel(string text, int x, int y) {
            Controls.Add(new Label { Text = text, Left = x, Top = y, Width = 650, Height = 20 });
        }
        void SetControlsEnabled(bool enabled) {
            source.Enabled = destination.Enabled = browseSource.Enabled = browseDestination.Enabled = check.Enabled = extract.Enabled = enabled;
        }
        void Start(bool verify) {
            if (worker.IsBusy) return;
            if (!File.Exists(source.Text)) {
                MessageBox.Show(this, "Select Kingdom Rush Alliance.exe as the KR5 source."); return;
            }
            if (String.IsNullOrWhiteSpace(destination.Text)) {
                MessageBox.Show(this, "Select a destination folder."); return;
            }
            jobSource = source.Text; jobRoot = destination.Text;
            output.Clear(); SetControlsEnabled(false); worker.RunWorkerAsync(verify);
        }
    }
    static class Program {
        [STAThread]
        static int Main(string[] args) {
            string exeDir = AppDomain.CurrentDomain.BaseDirectory;
            string root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "kingdom_rush_genesis");
            string catalog = Path.GetFullPath(Path.Combine(exeDir, "..", "documentation", "assetList.md"));
            try {
                if (args.Length == 0) {
                    Application.EnableVisualStyles(); Application.SetCompatibleTextRenderingDefault(false);
                    Application.Run(new Window(root, catalog)); return 0;
                }
if (args.Length < 2 || (args[0] != "--check" && args[0] != "--extract"))
                    throw new ArgumentException("Usage: --check|--extract EXE [--root folder] [--catalog file]");
                for (int i = 2; i < args.Length; i += 2) {
                    if (i + 1 >= args.Length) throw new ArgumentException("Argument missing a value.");
                    if (args[i] == "--root") root = args[i + 1];
                    else if (args[i] == "--catalog") catalog = args[i + 1];
                    else throw new ArgumentException("Unknown argument: " + args[i]);
                }
                bool ok = Install.Run(args[1], root, catalog, args[0] == "--check",
                    delegate(string path) { Console.Write("Replace " + path + " with backup? [y/N] "); return String.Equals(Console.ReadLine(), "y", StringComparison.OrdinalIgnoreCase); },
                    Console.WriteLine);
                return ok ? 0 : 2;
            } catch (Exception e) {
                if (args.Length == 0) MessageBox.Show(e.Message, "KR5 Asset Extractor", MessageBoxButtons.OK, MessageBoxIcon.Error);
                else Console.Error.WriteLine(e.Message);
                return 1;
            }
        }
    }
}
