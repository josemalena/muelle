//
// Copyright (C) 2011-2012 Robert Dyer, Rico Tzschichholz
//
// This file is part of Plank.
//
// Plank is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Plank is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

namespace Plank {
  /**
   * A hover window that shows labels for dock items.
   * This window floats outside (but near) the dock.
   */
  public class HoverWindow : Gtk.Window {
    // Muelle: la punta del globo queda a ~9 px de la placa del Dock, como en Monterey (medido en Xvfb: con 12 quedaba a 14).
    const int PADDING = 7;

    // Muelle: la etiqueta del Dock de Monterey, medida en la iMac con Monterey 12.7.6 a 1x (16-11-2026,
    // capturas-20261116/dock-*): un globo de 28 px de alto con esquinas de 5, la puntita de 16×8 centrada hacia el ícono,
    // 14 px de margen a los lados del texto (13 px, casi negro en claro, blanco en oscuro). En claro, blanco translúcido con
    // un borde oscuro tenue; en oscuro, gris oscuro translúcido con borde negro y una línea clara por dentro.
    const int RADIO = 5;
    const int PUNTA_ANCHO = 16;
    const int PUNTA_ALTO = 8;
    const int MARGEN_LADOS = 14;
    const int MARGEN_ARRIBA = 6;

    Gtk.PositionType lado = Gtk.PositionType.BOTTOM;
    Gtk.CssProvider? css = null;

    static construct
    {
      set_accessible_role (Atk.Role.TOOL_TIP);
      set_css_name ("tooltip");
    }

    Gtk.Box box;
    Gtk.Label label;

    /**
     * The position manager of the dock this window belongs to, so the window
     * makes the same monitor or work area choice as the dock.
     */
    internal unowned PositionManager? position_manager { get; set; }

    public HoverWindow () {
      GLib.Object (type: Gtk.WindowType.POPUP, type_hint: Gdk.WindowTypeHint.TOOLTIP);
    }

    construct
    {
      init_tooltip_window (this);
      // Solo este globo: la vista previa de ventanas (PreviewWindow) sigue con el tooltip del tema.
      get_style_context ().add_class ("muelle-globo");

      box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
      add (box);
      box.show ();

      label = new Gtk.Label (null);
      label.set_line_wrap (true);
      box.pack_start (label, false, false, 0);
      poner_margenes ();
    }

    /** El espacio de la puntita va del lado del Dock; el resto es el margen del globo. */
    void poner_margenes () {
      box.set_margin_start (MARGEN_LADOS + (lado == Gtk.PositionType.RIGHT ? PUNTA_ALTO : 0));
      box.set_margin_end (MARGEN_LADOS + (lado == Gtk.PositionType.LEFT ? PUNTA_ALTO : 0));
      box.set_margin_top (MARGEN_ARRIBA + (lado == Gtk.PositionType.TOP ? PUNTA_ALTO : 0));
      box.set_margin_bottom (MARGEN_ARRIBA + (lado == Gtk.PositionType.BOTTOM ? PUNTA_ALTO : 0));
    }

    /** Claro u oscuro según el tema GTK (Samana-Oscuro, Constanza-Oscuro… o prefer-dark). */
    bool oscuro () {
      var s = Gtk.Settings.get_default ();
      if (s == null)
        return false;
      var tema = s.gtk_theme_name ?? "";
      return s.gtk_application_prefer_dark_theme || "Oscuro" in tema || "dark" in tema.down ();
    }

    void poner_letra () {
      var color = oscuro () ? "#ffffff" : "rgba(0, 0, 0, 0.88)";
      // El relleno y el borde del tooltip del tema GTK no cuentan: el globo es nuestro y sus medidas, las de arriba.
      var texto = ("tooltip.muelle-globo, tooltip.muelle-globo * { padding: 0; margin: 0; border: none; box-shadow: none; background: none; min-height: 0; }\n" +
                   "tooltip.muelle-globo label { font-family: \".SF NS\", \"Inter\", sans-serif; font-size: 13px; color: %s; text-shadow: none; }").printf (color);
      if (css == null) {
        css = new Gtk.CssProvider ();
        Gtk.StyleContext.add_provider_for_screen (get_screen (), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 10);
      }
      try {
        css.load_from_data (texto, -1);
      } catch (Error e) {
        warning (e.message);
      }
    }

    /**
     * Shows and centers the window according to the x/y location specified
     * while accounting the dock's position.
     *
     * @param x the x location
     * @param y the y location
     * @param position the dock's position
     */
    public void show_at (int x, int y, Gtk.PositionType position) {
      unowned Gdk.Display display = get_display ();
      Gdk.Rectangle monitor;
      var monitor_at_point = display.get_monitor_at_point (x, y);

      if (position_manager == null || position_manager.use_monitor_geometry ()) {
        monitor = monitor_at_point.get_geometry ();
      } else {
        monitor = monitor_at_point.get_workarea ();
      }

      if (lado != position) {
        lado = position;
        poner_margenes ();
      }
      poner_letra ();
      queue_resize ();

      // realize and show the window early to have current allocation-dimensions
      // this is also needed for being able to move override-redirect windows
      // on mutter-derived window-managers
      show ();

      var width = get_allocated_width ();
      var height = get_allocated_height ();

      switch (position) {
      case Gtk.PositionType.BOTTOM:
        x = x - width / 2;
        y = y - height - PADDING;
        break;
      case Gtk.PositionType.TOP:
        x = x - width / 2;
        y = y + PADDING;
        break;
      case Gtk.PositionType.LEFT:
        x = x + PADDING;
        y = y - height / 2;
        break;
      case Gtk.PositionType.RIGHT:
        x = x - width - PADDING;
        y = y - height / 2;
        break;
      }

      x = x.clamp (monitor.x, monitor.x + monitor.width - width);
      y = y.clamp (monitor.y, monitor.y + monitor.height - height);

      move (x, y);
    }

    /**
     * Set the tooltip-text to show
     *
     * @param text the text to show
     */
    public void set_text (string text) {
      label.set_text (text);
      if (text != null && text.length > 0)
        label.show ();
      else
        label.hide ();
    }

    /**
     * {@inheritDoc}
     */
    public override bool draw (Cairo.Context cr) {
      var w = get_allocated_width ();
      var h = get_allocated_height ();
      if (!get_screen ().is_composited ()) {
        // Sin compositor no hay transparencia: el globo de antes, con la forma de la ventana.
        draw_tooltip_window (this, cr);
        return base.draw (cr);
      }
      cr.save ();
      cr.set_operator (Cairo.Operator.CLEAR);
      cr.paint ();
      cr.restore ();
      shape_combine_region (null);

      var negro = oscuro ();
      trazar_globo (cr, 0.5, 0.5, w - 1.0, h - 1.0);
      if (negro)
        cr.set_source_rgba (0.13, 0.13, 0.14, 0.62);
      else
        cr.set_source_rgba (1, 1, 1, 0.64);
      cr.fill_preserve ();
      cr.set_line_width (1.0);
      cr.set_source_rgba (0, 0, 0, negro ? 0.85 : 0.18);
      cr.stroke ();
      if (negro) {
        // La línea clara de adentro del globo oscuro.
        trazar_globo (cr, 1.5, 1.5, w - 3.0, h - 3.0);
        cr.set_source_rgba (1, 1, 1, 0.18);
        cr.stroke ();
      }

      return base.draw (cr);
    }

    /** El globo: un rectángulo redondeado con la puntita en el medio del lado que da al Dock. */
    void trazar_globo (Cairo.Context cr, double x, double y, double w, double h) {
      double ab = lado == Gtk.PositionType.BOTTOM ? PUNTA_ALTO : 0, ar = lado == Gtk.PositionType.TOP ? PUNTA_ALTO : 0;
      double iz = lado == Gtk.PositionType.RIGHT ? PUNTA_ALTO : 0, de = lado == Gtk.PositionType.LEFT ? PUNTA_ALTO : 0;
      double x0 = x + iz, y0 = y + ar, x1 = x + w - de, y1 = y + h - ab;
      double cx = (x0 + x1) / 2.0, cy = (y0 + y1) / 2.0, m = PUNTA_ANCHO / 2.0;
      cr.new_path ();
      cr.move_to (x0 + RADIO, y0);
      if (ar > 0) { cr.line_to (cx - m, y0); cr.line_to (cx, y); cr.line_to (cx + m, y0); }
      cr.arc (x1 - RADIO, y0 + RADIO, RADIO, -Math.PI / 2, 0);
      if (de > 0) { cr.line_to (x1, cy - m); cr.line_to (x + w, cy); cr.line_to (x1, cy + m); }
      cr.arc (x1 - RADIO, y1 - RADIO, RADIO, 0, Math.PI / 2);
      if (ab > 0) { cr.line_to (cx + m, y1); cr.line_to (cx, y + h); cr.line_to (cx - m, y1); }
      cr.arc (x0 + RADIO, y1 - RADIO, RADIO, Math.PI / 2, Math.PI);
      if (iz > 0) { cr.line_to (x0, cy + m); cr.line_to (x, cy); cr.line_to (x0, cy - m); }
      cr.arc (x0 + RADIO, y0 + RADIO, RADIO, Math.PI, 3 * Math.PI / 2);
      cr.close_path ();
    }
  }

  /**
   * Sets a popup window up to look like a tooltip, as the dock's hover
   * labels and window previews do.
   *
   * @param window the window
   */
  internal void init_tooltip_window (Gtk.Window window) {
    window.app_paintable = true;
    window.resizable = false;

    unowned Gdk.Screen screen = window.get_screen ();
    window.set_visual (screen.get_rgba_visual () ?? screen.get_system_visual ());

    window.get_style_context ().add_class (Gtk.STYLE_CLASS_TOOLTIP);
  }

  /**
   * Draws a tooltip-like window's background and frame from the theme.
   * Without compositing the window can't be transparent, so it is shaped
   * to them instead.
   *
   * @param window the window
   * @param cr the context to draw on
   */
  internal void draw_tooltip_window (Gtk.Window window, Cairo.Context cr) {
    var width = window.get_allocated_width ();
    var height = window.get_allocated_height ();
    unowned Gtk.StyleContext context = window.get_style_context ();
    var screen = window.get_screen ();

    if (screen.is_composited ()) {
      cr.save ();
      cr.set_operator (Cairo.Operator.CLEAR);
      cr.paint ();
      cr.restore ();

      window.shape_combine_region (null);

      context.render_background (cr, 0, 0, width, height);
      context.render_frame (cr, 0, 0, width, height);
    } else {
      var surface = window.get_window ().create_similar_surface (Cairo.Content.COLOR_ALPHA, width, height);
      var compat_cr = new Cairo.Context (surface);

      context.render_background (compat_cr, 0, 0, width, height);
      context.render_frame (compat_cr, 0, 0, width, height);

      var region = Gdk.cairo_region_create_from_surface (surface);
      window.shape_combine_region (region);
    }
  }
}
