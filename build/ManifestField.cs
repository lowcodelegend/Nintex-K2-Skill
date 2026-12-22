// Optional authoring hints on the actual deserialization model. The export tool
// discovers property names, JSON aliases, collection types and references itself.
using System;

[AttributeUsage(AttributeTargets.Property)]
internal sealed class ManifestFieldAttribute : Attribute
{
    public bool Required { get; set; }
    public bool AllowNull { get; set; }
    public string Help { get; set; }
    public string Options { get; set; }
    // Portable full-string pattern, without the runtime-specific anchors.
    public string PatternBody { get; set; }
    // Each value in a string-to-string map. The keys are validated by the CLI.
    public string ValuePatternBody { get; set; }
    public int Min { get; set; }
    public int Max { get; set; }
    public ManifestFieldAttribute()
    {
        Min = Int32.MinValue;
        Max = Int32.MaxValue;
    }
}
