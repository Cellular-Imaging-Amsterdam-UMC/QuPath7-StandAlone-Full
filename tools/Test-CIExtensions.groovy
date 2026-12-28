import java.awt.Color
import java.awt.image.BufferedImage
import java.awt.image.DataBuffer
import java.awt.image.Raster
import java.util.concurrent.Callable
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import javafx.application.Platform
import javafx.scene.control.Button
import javafx.scene.control.ComboBox
import javafx.scene.control.MenuButton
import javafx.scene.control.TabPane
import javafx.scene.control.TitledPane
import javafx.stage.Stage
import javafx.stage.Window
import qupath.lib.color.ColorModelFactory
import qupath.lib.gui.QuPathGUI
import qupath.lib.gui.prefs.PathPrefs
import qupath.lib.gui.viewer.overlays.PixelClassificationOverlay
import qupath.lib.images.ImageData
import qupath.lib.images.servers.ImageChannel
import qupath.lib.images.servers.PixelType
import qupath.lib.images.servers.WrappedBufferedImageServer
import qupath.lib.objects.PathObjects
import qupath.lib.objects.classes.PathClass
import qupath.lib.regions.ImagePlane
import qupath.lib.regions.RegionRequest
import qupath.lib.roi.ROIs

def userDirectory = new File(System.getenv('QUPATH_BASE'), 'QuPathExtensions').canonicalFile
def extensions = new File(userDirectory, 'extensions')
PathPrefs.userPathProperty().set(userDirectory.absolutePath)

def onFx = { Closure action ->
    def task = new FutureTask(action as Callable)
    Platform.runLater(task)
    task.get(30, TimeUnit.SECONDS)
}
def waitFor = { int seconds, Closure probe ->
    def deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(seconds)
    def result
    while (!(result = onFx(probe)) && System.nanoTime() < deadline)
        Thread.sleep(100)
    result
}
def window = { String title ->
    Window.windows.find { it instanceof Stage && it.showing && it.title == title }
}
def actionFrom = { menu, String label, String jarStem ->
    def item = menu.items.find { it.text.startsWith(label) }
    assert item?.onAction != null: "Menu action missing: $label"
    def jar = new File(item.onAction.class.protectionDomain.codeSource.location.toURI()).canonicalFile
    assert jar.parentFile == extensions && jar.name.startsWith(jarStem + '-'): "Unexpected extension source: $jar"
    item
}
def rectangle = { int x, int y, int width, int height, PathClass pathClass ->
    PathObjects.createAnnotationObject(ROIs.createRectangleROI(x, y, width, height, ImagePlane.getDefaultPlane()), pathClass)
}
def sample = { String name, Closure paint ->
    def image = new BufferedImage(256, 192, BufferedImage.TYPE_INT_RGB)
    def graphics = image.createGraphics()
    try {
        paint(graphics)
    } finally {
        graphics.dispose()
    }
    new ImageData(new WrappedBufferedImageServer(name, image), ImageData.ImageType.OTHER)
}
def startup = new FutureTask({
    Platform.setImplicitExit(false)
    QuPathGUI.createInstance(new Stage())
} as Callable)
Platform.startup(startup)

try {
    def gui = startup.get(30, TimeUnit.SECONDS)
    def extension = { String name ->
        def menu = waitFor(30) { gui.getMenu('Extensions', false)?.items?.find { it.text == name } }
        assert menu != null: "$name did not register its Extensions menu"
        menu
    }
    def tests = [
        CI_WORKFLOW_BUNDLE_SMOKE_OK: {
            def workflow = extension('CI Workflow')
            def drift = extension('CI Drift Correction')
            def analysis = extension('CI Analysis')
            def classifier = extension('CI Object Classifier')
            def mcp = extension('CI MCP Server')
            onFx {
                def guides = gui.getMenu('Extensions', false).items.findAll { it.properties.get('ci.guide') }
                assert guides.size() >= 13
                assert guides.every { it.items*.text.containsAll(['Open example Groovy script','Open documentation']) }
                assert gui.toolBar.items.find { it.id == 'ci-quick-workflow' }
                assert gui.toolBar.items.find { it.id == 'ci-quick-extensions' }
                actionFrom(workflow, 'Open Workflow', 'qupath-ci-workflow')
                actionFrom(analysis, 'Open Analysis', 'qupath-ci-analysis')
                actionFrom(analysis, 'Plate Analysis', 'qupath-ci-analysis')
                actionFrom(analysis, 'Track Analysis', 'qupath-ci-analysis')
                actionFrom(drift, 'Correct Drift', 'qupath-ci-drift-correction')
                actionFrom(analysis, 'Export project data', 'qupath-ci-analysis')
                actionFrom(classifier, 'Apply Object Classifier', 'qupath-ci-object-classifier')
                actionFrom(mcp, 'Local MCP', 'qupath-ci-mcp-server')
            }
            def data = sample('diagnostics-interactive-analysis') { graphics ->
                graphics.color = Color.BLACK
                graphics.fillRect(0, 0, 256, 192)
            }
            def interactive = onFx {
                data.hierarchy.addObject(rectangle(12, 12, 200, 150, null))
                [5.0, 12.0, 20.0].eachWithIndex { value, i ->
                    def roi = ROIs.createRectangleROI(24 + i * 18, 30, 12, 12, ImagePlane.getDefaultPlane())
                    def detection = PathObjects.createDetectionObject(roi)
                    detection.measurementList.put('Diagnostic intensity', value)
                    data.hierarchy.addObject(detection)
                }
                gui.viewer.setImageData(data)
                def workflowAction = actionFrom(workflow, 'Open Workflow', 'qupath-ci-workflow')
                def loader = workflowAction.onAction.class.classLoader
                def kinds = Class.forName('qupath.ext.ciworkflow.Workflow$Kind', false, loader)
                assert kinds.enumConstants.any { it.name() == 'INTERACTIVE_ANALYSIS' }
                actionFrom(analysis, 'Interactive Analysis', 'qupath-ci-analysis').fire()
                def opened = window('CI Analysis \u00B7 Interactive Analysis')
                assert opened != null: 'Interactive Analysis did not open'
                def root = opened.scene.root
                root.applyCss()
                root.layout()
                assert !root.lookup('#analysis-output-tabs').tabs*.text.contains('Images')
                def axis = root.lookup('#interactive-x')
                assert axis != null: 'The histogram measurement selector is missing'
                axis.value = 'Diagnostic intensity'
                axis.editor.text = 'Diagnostic intensity'
                root.lookup('#interactive-generate').fire()
                opened
            }
            try {
                def plotted = waitFor(75) {
                    def root = interactive.scene.root
                    root.applyCss()
                    root.layout()
                    root.lookup('#analysis-plots-items')?.value?.title() == 'Histogram'
                }
                assert plotted: 'Interactive Analysis did not generate a histogram'
                println 'INTERACTIVE_ANALYSIS_SMOKE_OK'
            } finally {
                onFx { interactive.hide() }
            }
            println 'CI Workflow, CI Analysis, CI Object Classifier and CI MCP Server loaded from the bundle.'
        },
        CI_DECONVOLVE_SMOKE_OK: {
            def menu = extension('CI Deconvolve')
            extension('CI Denoise')
            extension('CI Deep Learning Segmentation')
            extension('CI Pixel Classifier')
            extension('CI Spectral Unmixing')
            extension('CI Tools')
            onFx {
                actionFrom(menu, 'Run deconvolution', 'qupath-ci-deconvolve')
                assert menu.graphic instanceof javafx.scene.image.ImageView:
                    'CI Deconvolve branding should appear on the extension menu'
                def names = gui.getMenu('Extensions', false).items*.text.findAll {
                    it !in ['CI Analysis', 'CI MCP Server', 'CI Object Classifier', 'CI Workflow']
                }
                def expected = [
                    'CI Confluence', 'CI Deconvolve', 'CI Denoise', 'CI Deep Learning Segmentation',
                    'CI Drift Correction', 'CI HCS', 'CI OMERO', 'CI Pixel Classifier', 'CI Spectral Unmixing', 'CI Tools', 'CI Trackastra'
                ]
                def start = names.indexOf(expected.first())
                assert names.drop(start).take(expected.size()) == expected:
                    "CI extensions are not grouped in the Extensions menu: $names"
                println "QuPath Extensions menu order: ${names.findAll { it }.join(' → ')}"
            }
            println 'CI Deconvolve registered the branded extension menu and deconvolution action.'
        },
        CI_DENOISE_SMOKE_OK: {
            def menu = extension('CI Denoise')
            def data = sample('diagnostics-ci-denoise') { graphics ->
                graphics.color = Color.GREEN
                graphics.fillRect(0, 0, 128, 192)
            }
            def run = onFx {
                gui.viewer.setImageData(data)
                assert menu.graphic instanceof javafx.scene.image.ImageView: 'CI Denoise icon missing from the menu'
                actionFrom(menu, 'Validate Noise2Noise model', 'qupath-ci-denoise')
                actionFrom(menu, 'Run Denoising', 'qupath-ci-denoise')
            }
            run.onAction.class.classLoader.loadClass('qupath.ext.cidenoise.CIDenoise')
                .getMethod('validateModel').invoke(null)
            Platform.runLater { run.fire() }
            assert waitFor(20) { window('CI Denoise') } != null: 'CI Denoise dialog did not open'
            def stableHeight = waitFor(20) {
                def stage = window('CI Denoise')
                stage?.icons ? stage.height : null
            }
            assert stableHeight != null: 'CI Denoise window icon is missing'
            Thread.sleep(250)
            def collapsed = onFx { window('CI Denoise').height }
            onFx {
                def root = window('CI Denoise').scene.root
                root.applyCss()
                root.layout()
                def runButton = root.lookupAll('.button').find { it.text == run.text }
                assert runButton?.text == 'Run Denoising' && runButton.width >= runButton.prefWidth(-1) - 1:
                    'CI Denoise run button label is inconsistent or clipped'
                assert !root.lookupAll('.check-box').any { it.text in ['Open result after processing', 'Add results to the project'] }:
                    'Project import and opening should be automatic'
                assert root.lookupAll('.check-box').any { it.text == 'Create max-Z projection' }:
                    'The max-Z projection control is missing'
                assert root.lookupAll('.combo-box').any { it.items*.toString().containsAll(['OME-Zarr', 'OME-TIFF']) }:
                    'The OME export formats are missing'
                root.lookupAll('.titled-pane').find { it.text == 'Advanced settings' }.expanded = true
            }
            assert waitFor(8) { window('CI Denoise').height > collapsed + 20 }:
                'CI Denoise window did not grow when Advanced settings opened'
            onFx {
                def root = window('CI Denoise').scene.root
                assert root.lookupAll('.combo-box').any { it.items*.toString().containsAll(['Auto', 'CPU', 'NVIDIA CUDA']) }:
                    'The Device options are missing'
                root.lookupAll('.titled-pane').find { it.text == 'Advanced settings' }.expanded = false
            }
            assert waitFor(8) { window('CI Denoise').height <= collapsed + 5 }:
                'CI Denoise window did not shrink when Advanced settings closed'
            onFx { window('CI Denoise').scene.root.lookupAll('.button').find { it.text == 'Cancel' }.fire() }
            println 'CI Denoise ran Noise2Noise-FMD on the CPU and resized its settings dialog.'
        },
        CI_SPECTRAL_UNMIXING_SMOKE_OK: {
            def menu = extension('CI Spectral Unmixing')
            def channels = [ImageChannel.getInstance('Source', 0x00ff00), ImageChannel.getInstance('Target', 0xff00ff)]
            def pixels = Raster.createBandedRaster(DataBuffer.TYPE_USHORT, 256, 192, 2, null)
            def color = ColorModelFactory.createColorModel(PixelType.UINT16, channels)
            def image = new BufferedImage(color, pixels, false, null)
            def server = new WrappedBufferedImageServer('diagnostics-ci-spectral-unmixing', image, channels)
            def run = onFx {
                gui.viewer.setImageData(new ImageData(server, ImageData.ImageType.FLUORESCENCE))
                assert menu.graphic instanceof javafx.scene.image.ImageView: 'CI Spectral Unmixing menu icon is missing'
                actionFrom(menu, 'Run Unmixing', 'qupath-ci-spectral-unmixing')
            }
            Platform.runLater { run.fire() }
            assert waitFor(20) { window('CI Spectral Unmixing')?.icons }:
                'CI Spectral Unmixing dialog did not open with its icon'
            onFx {
                def root = window('CI Spectral Unmixing').scene.root
                assert root.lookupAll('.combo-box').any { it.items*.toString().any { label -> label.startsWith('PICASSO-style') } }:
                    'CI Spectral Unmixing is missing its PICASSO method'
                root.lookupAll('.button').find { it.text == 'Cancel' }.fire()
            }
            println 'CI Spectral Unmixing loaded from the bundled JAR and opened its branded dialog.'
        },
        CI_TOOLS_SMOKE_OK: {
            def menu = extension('CI Tools')
            onFx {
                assert menu.graphic instanceof javafx.scene.image.ImageView: 'CI Tools icon is missing'
                actionFrom(menu, 'Compare images', 'qupath-ci-tools').fire()
                def stage = window('CI Tools')
                assert stage?.icons: 'CI Tools window did not open with its icon'
                def root = stage.scene.root
                root.applyCss()
                root.layout()
                assert ((TabPane)root.lookup('.tab-pane')).tabs*.text == ['Compare', 'Calibration']
                assert root.lookup('#ci-tools-run-compare')?.disabled
                stage.close()
            }
            println 'CI Tools opened the Compare and Calibration workspace.'
        },
        CI_PIXEL_SMOKE_OK: {
            def menu = extension('CI Pixel Classifier')
            def data = sample('diagnostics-ci-pixel') { graphics ->
                graphics.color = Color.RED
                graphics.fillRect(0, 0, 128, 192)
                graphics.color = Color.GREEN
                graphics.fillRect(128, 0, 128, 192)
            }
            def red = PathClass.fromString('Smoke red')
            def green = PathClass.fromString('Smoke green')
            def status = onFx {
                data.hierarchy.addObjects([rectangle(28, 28, 64, 64, red), rectangle(156, 28, 64, 64, green)])
                gui.viewer.setImageData(data)
                actionFrom(menu, 'Load classifier', 'qupath-ci-pixel-classifier').fire()
                def loader = window('CI Pixel Classifier \u00B7 Load classifier')
                assert loader != null: 'CI Pixel classifier loader did not open'
                loader.hide()
                actionFrom(menu, 'Train classifier', 'qupath-ci-pixel-classifier').fire()
                def workspace = window('CI Pixel Classifier')
                assert workspace != null: 'CI Pixel training workspace did not open'
                def train = workspace.scene.lookup('#train')
                assert train != null && !train.disabled: 'Train classifier button is unavailable'
                train.fire()
                workspace.scene.lookup('#workspace-status')
            }
            def prediction = waitFor(45) {
                def overlay = gui.viewer.customPixelLayerOverlay
                overlay instanceof PixelClassificationOverlay ? overlay.getPixelClassificationServer(data) : null
            }
            assert prediction != null: "Classifier produced no prediction: ${onFx { status.text }}"
            def labels = prediction.metadata.classificationLabels
            def raster = prediction.readRegion(RegionRequest.createInstance(prediction.path, 1, 0, 0, 256, 192)).raster
            assert labels[raster.getSample(60, 145, 0)] == red: 'Expected the red class outside the training annotations'
            assert labels[raster.getSample(188, 145, 0)] == green: 'Expected the green class outside the training annotations'
            println 'CI Pixel Classifier loaded, trained on two classes and correctly classified unseen pixels.'
        },
        CI_DL_SMOKE_OK: {
            def menuName = 'CI Deep Learning Segmentation'
            def menu = extension(menuName)
            def data = sample('diagnostics-ci-dl') { graphics ->
                graphics.color = Color.BLACK
                graphics.fillRect(0, 0, 256, 192)
                graphics.color = Color.WHITE
                graphics.fillOval(54, 46, 28, 28)
                graphics.fillOval(160, 103, 35, 35)
            }
            def controls = onFx {
                gui.viewer.setImageData(data)
                def region = rectangle(5, 5, 246, 182, null)
                data.hierarchy.addObject(region)
                data.hierarchy.selectionModel.setSelectedObject(region)
                def jar = 'qupath-ci-dl-segmentation'
                ['Training', 'Model Manager', '\u00B5SAM'].each { name ->
                    actionFrom(menu, name, jar).fire()
                    def opened = window("$menuName \u00B7 $name".toString())
                    assert opened != null: "$name did not open"
                    opened.hide()
                }
                actionFrom(menu, 'Prediction', jar).fire()
                def workspace = window("$menuName \u00B7 Prediction".toString())
                assert workspace != null: 'Prediction workspace did not open'
                def root = workspace.scene.root
                root.applyCss()
                root.layout()
                def tabs = (TabPane) root.lookup('.tab-pane')
                def expectedMethods = ['Cellpose 3.x', 'Cellpose-SAM 4+', 'Stardist', 'Stardist-QP', 'InstanSeg', 'Spotiflow']
                assert tabs?.tabs*.text == expectedMethods: "Unexpected prediction methods: ${tabs?.tabs*.text}"
                tabs.selectionModel.select(tabs.tabs.find { it.text == 'Cellpose-SAM 4+' })
                root.applyCss()
                root.layout()
                def samPresets = tabs.selectionModel.selectedItem.content.lookupAll('.menu-button')
                    .find { it instanceof MenuButton && it.text == 'Presets' }
                assert samPresets?.items*.text?.take(3) == ['Cellpose-SAM v2 \u00B7 ViT-L',
                    'Cellpose-DINO \u00B7 ViT-L', 'Cellpose-DINO Compact \u00B7 ViT-B']
                tabs.selectionModel.select(tabs.tabs.find { it.text == 'Cellpose 3.x' })
                root.applyCss()
                root.layout()
                def cp3 = tabs.selectionModel.selectedItem.content
                def cp3Presets = cp3.lookupAll('.menu-button').find { it instanceof MenuButton && it.text == 'Presets' }
                assert cp3Presets?.items*.text?.contains('Cellpose 3 \u00B7 TissueNet')
                def generalist = cp3Presets.items.find { it.text == 'Cellpose 3 \u00B7 Generalist' }
                assert generalist != null: 'Cellpose Generalist preset was not listed by its display name'
                generalist.fire()
                assert cp3.lookup('.model-selection')?.text == generalist.text
                def advanced = tabs.selectionModel.selectedItem.content.lookupAll('.titled-pane')
                    .find { it instanceof TitledPane && it.text == 'Advanced settings' }
                def expansion = advanced?.content?.lookup('#cell-expansion-method')
                assert !advanced.expanded && expansion?.value?.toString() == 'Automatic'
                assert expansion.items*.toString() == ['Automatic', 'QuPath', 'Python']
                def intensity = advanced.content.lookup('#intensity-method')
                assert intensity?.value?.toString() == 'Automatic'
                assert intensity.items*.toString() == ['Automatic', 'QuPath', 'Python', 'Fast histogram']
                intensity.selectionModel.select(3)
                assert intensity.value.toString() == 'Fast histogram'
                def device = advanced?.content?.children?.find { it instanceof ComboBox && it.items.contains('CPU') }
                assert device != null: 'Cellpose compute device setting is missing'
                device.value = 'CPU'
                def run = root.lookupAll('.button').find { it instanceof Button && it.text == 'Run prediction' }
                assert run != null && !run.disabled: 'Run prediction button is unavailable'
                run.fire()
                [status: root.lookup('.workspace-footer .label'), log: root.lookup('.runtime-log'),
                 stop: root.lookupAll('.button').find { it instanceof Button && it.text == 'Stop' }]
            }
            def outcome = waitFor(120) { ['Finished', 'Failed', 'Check inputs', 'Stopped'].find { it == controls.status?.text } }
            def log = onFx {
                if (!outcome)
                    controls.stop?.fire()
                controls.log?.text
            }
            assert outcome == 'Finished' && log?.contains('Added '): "Cellpose did not finish: $log"
            println 'CI DL Segmentation opened its four windows and completed an offline Cellpose 3 CPU prediction.'
        }
    ]
    if (System.getenv('QUPATH_DIAGNOSTICS_TEST_FLUORESFM') == '1') {
        tests.FLUORESFM_SMOKE_OK = {
            def menu = extension('CI Denoise')
            def loader = onFx { actionFrom(menu, 'Run Denoising', 'qupath-ci-denoise').onAction.class.classLoader }
            def denoise = loader.loadClass('qupath.ext.cidenoise.CIDenoise')
            def model = loader.loadClass('qupath.ext.cidenoise.CIDenoise$Model')
            def device = loader.loadClass('qupath.ext.cidenoise.CIDenoise$Device')
            def format = loader.loadClass('qupath.ext.cidenoise.CIDenoise$Format')
            def region = loader.loadClass('qupath.ext.cidenoise.CIDenoise$Region')
            def settings = loader.loadClass('qupath.ext.cidenoise.CIDenoise$FluoResFMSettings')
            def options = loader.loadClass('qupath.ext.cidenoise.CIDenoise$Options')
            def base = userDirectory.parentFile.toPath()
            def input = new BufferedImage(64, 64, BufferedImage.TYPE_USHORT_GRAY)
            for (int y = 0; y < 64; y++) {
                for (int x = 0; x < 64; x++) {
                    input.raster.setSample(x, y, 0, 100 + 2 * x + y)
                }
            }
            def output = java.nio.file.Files.createTempDirectory('qupath-fluoresfm-diagnostics-')
            def source = new WrappedBufferedImageServer('diagnostics-fluoresfm', input)
            try {
                def testOptions = options.newInstance(format.OME_TIFF, false, 64, 16, [0], device.CUDA,
                        base.resolve('PythonEnvs/qupathenv/python.exe'), model.FLUORESFM, 100,
                        settings.newInstance(base.resolve('models/fluoresfm'), 'widefield fluorescence microscopy'))
                def path = denoise.run(source, region.fullImage(source), output, testOptions)
                assert path.fileName.toString().contains('_fluoresfm'): "Unexpected FluoResFM output: $path"
                def image = javax.imageio.ImageIO.read(path.toFile())
                assert image?.width == 64 && image.height == 64: 'FluoResFM returned an invalid image'
                def samples = image.raster.getSamples(0, 0, 64, 64, 0, (float[])null)
                assert samples.every { Float.isFinite(it) }: 'FluoResFM output contains non-finite values'
                assert samples.min() < samples.max(): 'FluoResFM output is constant'
                println 'CI Denoise ran FluoResFM on NVIDIA CUDA and exported a readable OME-TIFF.'
            } finally {
                source.close()
                output.toFile().deleteDir()
            }
        }
    }
    def failures = []
    tests.each { marker, test ->
        try {
            test()
            println marker
        } catch (AssertionError | Exception error) {
            failures.add(marker)
            error.printStackTrace(System.out)
        } finally {
            onFx { Window.windows.findAll { it != gui.stage }.each { it.hide() } }
        }
    }
    if (failures)
        throw new IllegalStateException("CI extension smoke tests failed: $failures")
} finally {
    Platform.exit()
}
