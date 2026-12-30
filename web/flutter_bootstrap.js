{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: { canvasKitBaseUrl: "canvaskit/" },
  onEntrypointLoaded: async (initializer) => {
    try {
      const [runner] = await Promise.all([
        initializer.initializeEngine(),
        window.readerFontsReady,
      ]);
      await runner.runApp();
    } catch (error) {
      window.showReaderStartupError(error);
    }
  },
}).catch(window.showReaderStartupError);
