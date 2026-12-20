import CoreGraphics
import Vision

/// Busca en una foto lo que no se debe cortar al recortarla a la forma del widget.
///
/// Todo se hace en tu Mac con Vision. Las cajas salen en proporciones de la foto (0…1)
/// con el origen arriba a la izquierda, que es lo que espera `SmartCrop`.
enum PhotoAnalyzer {
    struct Framing {
        var focus = CGPoint(x: 0.5, y: 0.45)
        var faces: CGRect?      // lo que tiene prioridad absoluta
        var subject: CGRect?    // todo lo importante
    }

    static func framing(of image: CGImage) -> Framing {
        let faceRequest = VNDetectFaceRectanglesRequest()
        let humanRequest = VNDetectHumanRectanglesRequest()
        humanRequest.upperBodyOnly = false
        let animalRequest = VNRecognizeAnimalsRequest()
        let attentionRequest = VNGenerateAttentionBasedSaliencyImageRequest()
        let objectRequest = VNGenerateObjectnessBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: image).perform(
            [faceRequest, humanRequest, animalRequest, attentionRequest, objectRequest])

        // Caras, sin las pequeñitas del fondo (gente que pasaba por ahí).
        let faces = boxes(faceRequest.results, minConfidence: 0.5)
        let biggestFace = faces.map(\.height).max() ?? 0
        let mainFaces = faces.filter { $0.height >= biggestFace * 0.4 }
        let faceBox = union(mainFaces)

        // Personas de cuerpo entero: las que tienen una de esas caras o, si no hay caras, las grandes.
        let humans = boxes(humanRequest.results, minConfidence: 0.5)
        let biggestHuman = humans.map { $0.width * $0.height }.max() ?? 0
        let mainHumans = humans.filter { human in
            if let faceBox { return human.intersects(faceBox) }
            return human.width * human.height >= biggestHuman * 0.35
        }

        let pets = union(boxes(animalRequest.results, minConfidence: 0.4))
        let people = union(mainFaces + mainHumans)

        let subject: CGRect?
        if let people {
            subject = pets.map { people.union($0) } ?? people
        } else if let pets {
            subject = pets
        } else {
            // Ni personas ni mascotas: lo que más llama la atención.
            subject = salient(attentionRequest.results?.first, minConfidence: 0)
                ?? salient(objectRequest.results?.first, minConfidence: 0.3)
        }

        var framing = Framing()
        // Sin personas, las mascotas cuentan como «caras» para no cortarles la cabeza.
        framing.faces = faceBox ?? (people == nil ? pets : nil)
        framing.subject = subject
        if let center = (faceBox ?? subject).map({ CGPoint(x: $0.midX, y: $0.midY) }) {
            framing.focus = center
        }
        return framing
    }

    /// Cajas de las detecciones fiables, pasadas a origen arriba a la izquierda (Vision lo usa abajo).
    private static func boxes(_ observations: [VNDetectedObjectObservation]?, minConfidence: Float) -> [CGRect] {
        (observations ?? []).filter { $0.confidence >= minConfidence }.map { flipped($0.boundingBox) }
    }

    /// Zona llamativa de un mapa de saliencia. Si ocupa casi toda la foto no ayuda a encuadrar.
    private static func salient(_ observation: VNSaliencyImageObservation?, minConfidence: Float) -> CGRect? {
        guard let box = union(boxes(observation?.salientObjects, minConfidence: minConfidence)),
              box.width * box.height < 0.85 else { return nil }
        return box
    }

    private static func flipped(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
    }

    private static func union(_ rects: [CGRect]) -> CGRect? {
        guard let first = rects.first else { return nil }
        return rects.dropFirst().reduce(first) { $0.union($1) }
    }
}
