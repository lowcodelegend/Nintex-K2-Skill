using System;
using System.Collections.Generic;

// Host inside the trusted service. Its adapter supplies the SDK callback and
// the server-owned destination map. Never expose the callback inputs as fields.
public static class K2AppAccess
{
    public static IDictionary<string,bool> Menu(IDictionary<string,Guid> destinations,
        Func<Guid,long> effectiveRights, long execute)
    {
        if (execute <= 0 || (execute & (execute - 1)) != 0 || destinations.Count == 0)
            throw new ArgumentException("Invalid Execute mask or empty menu.");
        var result = new Dictionary<string,bool>(StringComparer.OrdinalIgnoreCase);
        foreach (var entry in destinations)
        {
            if (entry.Value == Guid.Empty || !System.Text.RegularExpressions.Regex.IsMatch(
                    entry.Key, @"\A[A-Za-z][A-Za-z0-9]*\z"))
                throw new ArgumentException("Invalid destination.");
            var rights = effectiveRights(entry.Value);
            if (rights < 0) throw new InvalidOperationException("Unrestricted or unknown identity. Verify separately.");
            result.Add("Can" + entry.Key, (rights & execute) == execute);
        }
        return result;
    }
}
