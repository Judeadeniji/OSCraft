//! OSCraft — Form Components
//!
//! Wrappers around kit.form with OSCraft-specific options and Arc styling.
//!
//! All use tokens(c) from kit.tokens(c) for colors.
const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;

pub const FieldOptions = struct {
    hint: []const u8 = "",
    err: []const u8 = "",
    required: bool = false,
};

pub const RadioGroupOptions = struct {
    horizontal: bool = false,
    disabled: bool = false,
};

pub const SelectOptions = struct {
    placeholder: []const u8 = "Choose…",
    width: f32 = 200,
    disabled: bool = false,
};

pub const NumberInputOptions = struct {
    min: f64 = -std.math.inf(f64),
    max: f64 = std.math.inf(f64),
    step: f64 = 1,
    decimals: u8 = 0,
    width: f32 = 140,
};

/// A form field: label, then control, then hint or error.
pub fn field(c: *ui.Context, label: []const u8, opts: FieldOptions) kit.Field {
    return kit.field(c, label, .{
        .hint = opts.hint,
        .err = opts.err,
        .required = opts.required,
    });
}

/// Radio group with horizontal/vertical layout.
pub fn radioGroup(c: *ui.Context, options: []const []const u8, selected: *usize, opts: RadioGroupOptions) bool {
    return kit.radioGroup(c, options, selected, .{
        .horizontal = opts.horizontal,
        .disabled = opts.disabled,
    });
}

/// Select dropdown with placeholder, width, disabled.
pub fn select(c: *ui.Context, id: []const u8, options: []const []const u8, selected: *?usize, opts: SelectOptions) bool {
    return kit.select(c, id, options, selected, .{
        .placeholder = opts.placeholder,
        .width = opts.width,
        .disabled = opts.disabled,
    });
}

/// Number input with increment/decrement buttons.
pub fn numberInput(c: *ui.Context, value: *f64, opts: NumberInputOptions) bool {
    return kit.numberInput(c, value, .{
        .min = opts.min,
        .max = opts.max,
        .step = opts.step,
        .decimals = opts.decimals,
        .width = opts.width,
    });
}
