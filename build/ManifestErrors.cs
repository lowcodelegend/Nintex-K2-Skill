// JavaScriptSerializer reports type errors without naming the field. After a failed
// read, compare the raw JSON with the model and describe the first field that differs.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Reflection;
using System.Web.Script.Serialization;

internal static class ManifestErrors
{
    internal static string Explain(string json, Type model, Exception failure)
    {
        try
        {
            var raw = new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.DeserializeObject(json);
            return Find(raw, model, "", null) ?? failure.Message;
        }
        catch (Exception)
        {
            // Malformed JSON. The original message already gives its position.
            return failure.Message;
        }
    }

    private static string Find(object raw, Type type, string path, string help)
    {
        if (raw == null) return null;
        type = Nullable.GetUnderlyingType(type) ?? type;
        var map = raw as IDictionary<string, object>;
        var list = raw is string ? null : raw as IEnumerable;
        if (map != null) list = null;
        if (type == typeof(object)) return null;
        if (type == typeof(string) || type.IsPrimitive || type.IsEnum || type == typeof(decimal) || type == typeof(DateTime) || type == typeof(Guid))
        {
            if (map != null || list != null) return Describe(path, type, raw, help);
            return Accepts(raw, type) ? null : Describe(path, type, raw, help);
        }
        var value = DictionaryValue(type);
        if (value != null)
        {
            if (map == null) return Describe(path, type, raw, help);
            return map.Select(e => Find(e.Value, value, Join(path, e.Key), null)).FirstOrDefault(m => m != null);
        }
        var item = ItemType(type);
        if (item != null)
        {
            if (list == null) return Describe(path, type, raw, help);
            var i = 0;
            foreach (var entry in list)
            {
                var found = Find(entry, item, path + "[" + i++ + "]", help);
                if (found != null) return found;
            }
            return null;
        }
        if (map == null) return Describe(path, type, raw, help);
        foreach (var entry in map)
        {
            var property = type.GetProperty(entry.Key, BindingFlags.Public | BindingFlags.Instance | BindingFlags.IgnoreCase);
            if (property == null || !property.CanWrite) continue;
            var field = (ManifestFieldAttribute)Attribute.GetCustomAttribute(property, typeof(ManifestFieldAttribute));
            var found = Find(entry.Value, property.PropertyType, Join(path, entry.Key), field == null ? null : field.Help);
            if (found != null) return found;
        }
        return null;
    }

    private static bool Accepts(object raw, Type type)
    {
        var text = raw as string;
        if (type == typeof(string)) return true;
        if (type == typeof(bool)) { bool b; return raw is bool || (text != null && bool.TryParse(text, out b)); }
        if (type.IsPrimitive || type == typeof(decimal))
        {
            if (raw is bool) return false;
            decimal n;
            var ok = decimal.TryParse(text ?? Convert.ToString(raw, CultureInfo.InvariantCulture), NumberStyles.Any, CultureInfo.InvariantCulture, out n);
            return ok && (type == typeof(decimal) || type == typeof(double) || type == typeof(float) || text == null || n == decimal.Truncate(n));
        }
        return true;
    }

    private static string Describe(string path, Type type, object raw, string help)
    {
        return (path.Length == 0 ? "The document" : path) + " expects " + Expected(type) + ", but contains " + Actual(raw) + "." +
            (path.Length == 0 ? "" : " Example: \"" + path.Substring(path.LastIndexOf('.') + 1).Split('[')[0] + "\": " + Example(type) + ".") +
            (help == null ? "" : " " + help);
    }

    private static string Expected(Type type)
    {
        if (type == typeof(string)) return "text";
        if (type == typeof(bool)) return "true or false";
        if (type == typeof(decimal) || type == typeof(double) || type == typeof(float)) return "a number";
        if (type.IsPrimitive) return "a whole number";
        if (DictionaryValue(type) != null) return "an object of named values";
        var item = ItemType(type);
        if (item != null) return "a list of " + (item == typeof(string) ? "text values" : item.IsPrimitive ? "values" : "objects");
        return type.IsValueType ? "text" : "an object";
    }

    private static string Example(Type type)
    {
        if (type == typeof(string)) return "\"text\"";
        if (type == typeof(bool)) return "true";
        if (type.IsPrimitive || type == typeof(decimal)) return "10";
        if (DictionaryValue(type) != null) return "{\"Name\": " + Example(DictionaryValue(type)) + "}";
        var item = ItemType(type);
        if (item != null) return "[" + Example(item) + "]";
        return type.IsValueType ? "\"text\"" : "{ ... }";
    }

    private static string Actual(object raw)
    {
        if (raw is IDictionary<string, object>) return "an object";
        var text = raw as string;
        if (text != null) return "the text \"" + (text.Length > 40 ? text.Substring(0, 40) + "..." : text) + "\"";
        if (raw is bool) return (bool)raw ? "true" : "false";
        return raw is IEnumerable ? "a list" : "the number " + Convert.ToString(raw, CultureInfo.InvariantCulture);
    }

    private static string Join(string path, string name) { return path.Length == 0 ? name : path + "." + name; }

    private static Type Generic(Type type, Type open)
    {
        return new[] { type }.Concat(type.GetInterfaces()).FirstOrDefault(t => t.IsGenericType && t.GetGenericTypeDefinition() == open);
    }

    private static Type DictionaryValue(Type type)
    {
        var map = Generic(type, typeof(IDictionary<,>));
        return map == null ? null : map.GetGenericArguments()[1];
    }

    private static Type ItemType(Type type)
    {
        if (type == typeof(string)) return null;
        if (type.IsArray) return type.GetElementType();
        var list = Generic(type, typeof(IEnumerable<>));
        return list == null ? null : list.GetGenericArguments()[0];
    }
}
