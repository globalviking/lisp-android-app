(load "~/quicklisp/setup.lisp")
(ql:quickload :cl-json)
(ql:quickload :uiop)

(defpackage :hybrid-app
  (:use :cl))
(in-package :hybrid-app)

(defvar *bridge* nil)

(defun start-bridge ()
  (format t "[*] Launching Python Bridge...~%")
  (setf *bridge* (uiop:launch-program "python bridge.py" 
                                      :input :stream 
                                      :output :stream
                                      :error-output :output)))

(defun send-cmd (cmd)
  "Sends a Lisp list as JSON to the bridge."
  (let ((str (cl-json:encode-json-to-string cmd)))
    (write-line str (uiop:process-info-input *bridge*))
    (force-output (uiop:process-info-input *bridge*))))

(defun read-msg ()
  "Reads a JSON line from the bridge."
  (let ((line (read-line (uiop:process-info-output *bridge*) nil nil)))
    (when line
      (cl-json:decode-json-from-string line))))

(defun get-response ()
  "Reads until it finds a message from 'main'. Ignores events. Handles EOF."
  (loop
    (let ((msg (read-msg)))
      ;; 1. Check if Bridge Died
      (unless msg
        (format t "[CRITICAL] Bridge closed connection unexpectedly.~%")
        (return nil))
      
      ;; 2. Process Message
      (let ((src (cdr (assoc :source msg)))
            (data (cdr (assoc :data msg))))
        
        (cond
          ;; Return the data if it is from the main response channel
          ((string= src "main") 
           (return data))
          
          ;; Otherwise log and ignore
          (t (format t "[LOG] Ignored event: ~a~%" (if (assoc :type data) 
                                                        (cdr (assoc :type data)) 
                                                        data))))))))

(defun run ()
  (start-bridge)
  
  (format t "[*] Bridge running. Initializing UI...~%")

  ;; 1. New Activity
  (send-cmd `((:method . "newActivity") 
              (:params . ((:type . 0) (:label . "Lisp Final") (:interceptBackButton . t)))))
  
  (let* ((resp (get-response))
         (aid (if (listp resp) (car resp) resp)))
    
    (format t "[*] Activity Created. ID: ~a~%" aid)

    ;; 2. Create Layout
    (send-cmd `((:method . "createLinearLayout") 
                (:params . ((:aid . ,aid) (:vertical . t)))))
    
    (let ((lid (get-response)))
      (format t "[*] Layout Created. ID: ~a~%" lid)

      ;; 3. Create Widgets
      (send-cmd `((:method . "createTextView")
                  (:params . ((:aid . ,aid) (:parent . ,lid)
                              (:text . "Final Test") 
                              (:textsize . 30)
                              (:gravity . 1)))))
      (get-response) ;; Ignore ID

      ;; --- CRITICAL CHANGE: SAVE THE INPUT ID ---
      (send-cmd `((:method . "createEditText")
                  (:params . ((:aid . ,aid) (:parent . ,lid)
                              (:text . "")
                              (:hint . "Type here..."))))) ;; Removed string :id
      
      ;; We capture the returned Integer ID into 'input-id'
      (let ((input-id (get-response)))
        (format t "[*] Input Field Created. Numeric ID: ~a~%" input-id)

        (send-cmd `((:method . "createButton")
                    (:params . ((:aid . ,aid) (:parent . ,lid)
                                (:text . "CLICK ME") 
                                (:allcaps . t)))))
        (get-response) ;; Ignore Button ID

        ;; 4. Event Loop
        (format t "[*] Entering Event Loop...~%")
        (loop
          (let ((msg (read-msg)))
             ;; Check for EOF
             (unless msg (return))
             
             (let* ((source (cdr (assoc :source msg)))
                    (data (cdr (assoc :data msg)))
                    (type (if (listp data) (cdr (assoc :type data)) "unknown")))
               
               (unless (or (string= type "unknown") (string= type "doFrame"))
                  (format t "[EVENT] ~a~%" type))
               
               ;; --- CLICK HANDLER ---
               (when (and (string= source "event") 
                          (string= type "click"))
                  
                  (format t "[ACTION] Requesting text using ID: ~a~%" input-id)
                  
                  ;; USE THE NUMERIC ID HERE!
                  (send-cmd `((:method . "getText") 
                              (:params . ((:aid . ,aid) (:id . ,input-id)))))
                  
                  (let ((raw-resp (get-response)))
                    ;; Handle string vs object response
                    (let ((txt (if (stringp raw-resp) raw-resp (cdr (assoc :text raw-resp)))))
                      (format t "[RESULT] User typed: ~a~%" txt)
                      (send-cmd `((:method . "toast") 
                                  (:params . ((:text . ,(format nil "Got: ~a" txt)) 
                                              (:long . t))))))))
                                            
               ;; --- EXIT HANDLER ---
               (when (and (string= source "event") (string= type "back"))
                  (send-cmd `((:method . "finishActivity") (:params . ((:aid . ,aid)))))
                  (return)))))))))

(run)
